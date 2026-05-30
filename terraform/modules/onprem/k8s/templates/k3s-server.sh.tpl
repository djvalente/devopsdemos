#!/bin/bash
# Fail loud: any unhandled error stops the script and cloud-init reports failure
set -euo pipefail

log() { echo "[k3s-server-init] $(date -Iseconds) $*"; }

# Retry wrapper for commands that can fail transiently (network, API flakes)
retry() {
  local max=$1; shift
  local delay=10
  local i
  for i in $(seq 1 "$max"); do
    if "$@"; then return 0; fi
    log "command failed (attempt $i/$max): $*"
    sleep "$delay"
  done
  log "ERROR: command failed after $max attempts: $*"
  return 1
}

# ---------- Instance metadata (IMDSv2) ----------
IMDS_TOKEN=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" \
  -H "X-aws-ec2-metadata-token-ttl-seconds: 300")
PRIVATE_IP=$(curl -s -H "X-aws-ec2-metadata-token: $IMDS_TOKEN" \
  http://169.254.169.254/latest/meta-data/local-ipv4)
PUBLIC_IP=$(curl -s -H "X-aws-ec2-metadata-token: $IMDS_TOKEN" \
  http://169.254.169.254/latest/meta-data/public-ipv4 || echo "")

# ---------- k3s install ----------
TLS_SAN_ARGS="--tls-san=$PRIVATE_IP"
if [ -n "$PUBLIC_IP" ]; then
  TLS_SAN_ARGS="$TLS_SAN_ARGS --tls-san=$PUBLIC_IP"
fi

log "Installing k3s server..."
retry 5 bash -c "curl -sfL https://get.k3s.io | K3S_TOKEN='${k3s_token}' sh -s - server \
  --cluster-cidr='${pod_cidr}' \
  --service-cidr='${service_cidr}' \
  --node-ip='$PRIVATE_IP' \
  --advertise-address='$PRIVATE_IP' \
  $TLS_SAN_ARGS \
  --flannel-backend=vxlan \
  --write-kubeconfig-mode=644 \
  --disable=traefik \
  --node-taint node-role.kubernetes.io/control-plane=:NoSchedule"

export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

log "Waiting for k3s API to be ready..."
for i in $(seq 1 60); do
  if kubectl get nodes &>/dev/null; then
    log "k3s API is ready"
    break
  fi
  sleep 5
done
kubectl get nodes  # will exit non-zero if still not ready, tripping set -e

# ---------- Monitoring namespace ----------
kubectl apply -f - <<'EOF'
apiVersion: v1
kind: Namespace
metadata:
  name: monitoring
EOF

# ---------- Helm install ----------
if ! command -v helm >/dev/null 2>&1; then
  log "Installing helm..."
  retry 5 bash -c "curl -sfL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash"
fi

log "Adding prometheus-community helm repo..."
retry 5 helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
retry 5 helm repo update

# upgrade --install is idempotent: works whether or not the release exists,
# and recovers from failed previous installs
log "Installing kube-prometheus-stack (may take 3-5 min)..."
retry 3 helm upgrade --install prometheus prometheus-community/kube-prometheus-stack \
  --namespace monitoring \
  --create-namespace \
  --set grafana.enabled=false \
  --set prometheus.service.type=NodePort \
  --set prometheus.service.nodePort=30090 \
  --set 'prometheus-node-exporter.tolerations[0].operator=Exists' \
  --wait --timeout 600s

# ---------- Verify Prometheus is actually scraping ----------
log "Verifying Prometheus is scraping targets..."
for i in $(seq 1 60); do
  UP_COUNT=$(curl -s "http://localhost:30090/api/v1/query?query=up" \
    | python3 -c 'import sys,json; d=json.load(sys.stdin); print(len(d.get("data",{}).get("result",[])))' 2>/dev/null || echo "0")
  if [ "$UP_COUNT" -gt 0 ]; then
    log "Prometheus has $UP_COUNT scrape targets"
    break
  fi
  sleep 5
done

if [ "$UP_COUNT" -eq 0 ]; then
  log "ERROR: Prometheus has no scrape targets after install"
  kubectl get pods -n monitoring
  exit 1
fi

# ---------- Loki + Promtail (log aggregation) ----------
log "Adding grafana helm repo for Loki..."
retry 5 helm repo add grafana https://grafana.github.io/helm-charts
retry 5 helm repo update

log "Installing Loki (single-binary mode)..."
retry 3 helm upgrade --install loki grafana/loki \
  --namespace monitoring \
  --set deploymentMode=SingleBinary \
  --set loki.auth_enabled=false \
  --set loki.commonConfig.replication_factor=1 \
  --set loki.schemaConfig.configs[0].from="2024-01-01" \
  --set loki.schemaConfig.configs[0].store=tsdb \
  --set loki.schemaConfig.configs[0].object_store=filesystem \
  --set loki.schemaConfig.configs[0].schema=v13 \
  --set loki.schemaConfig.configs[0].index.prefix=loki_index_ \
  --set loki.schemaConfig.configs[0].index.period=24h \
  --set loki.storage.type=filesystem \
  --set singleBinary.replicas=1 \
  --set 'singleBinary.tolerations[0].operator=Exists' \
  --set singleBinary.persistence.size=10Gi \
  --set read.replicas=0 \
  --set write.replicas=0 \
  --set backend.replicas=0 \
  --set gateway.enabled=false \
  --set chunksCache.enabled=false \
  --set resultsCache.enabled=false \
  --wait --timeout 600s

log "Installing Promtail (log collector)..."
retry 3 helm upgrade --install promtail grafana/promtail \
  --namespace monitoring \
  --set "config.clients[0].url=http://loki.monitoring.svc.cluster.local:3100/loki/api/v1/push" \
  --set 'tolerations[0].operator=Exists' \
  --wait --timeout 300s

# Expose Loki via NodePort so the standalone Grafana EC2 can reach it
log "Creating Loki NodePort service..."
kubectl apply -f - <<'LOKISVC'
apiVersion: v1
kind: Service
metadata:
  name: loki-nodeport
  namespace: monitoring
spec:
  type: NodePort
  selector:
    app.kubernetes.io/name: loki
    app.kubernetes.io/component: single-binary
  ports:
    - port: 3100
      targetPort: 3100
      nodePort: 30100
      protocol: TCP
LOKISVC

# Verify Loki is reachable
log "Verifying Loki is ready..."
for i in $(seq 1 60); do
  if curl -sf "http://localhost:30100/ready" >/dev/null 2>&1; then
    log "Loki is ready on NodePort 30100"
    break
  fi
  sleep 5
done

log "k3s server setup complete"
