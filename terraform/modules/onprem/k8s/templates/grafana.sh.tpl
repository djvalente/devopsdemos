#!/bin/bash
# Fail loud so cloud-init reports failure on any unhandled error
set -euo pipefail

# Robust apt wrapper — retries until the lock is free
apt_get_install() {
  local retries=30
  for i in $(seq 1 $retries); do
    if DEBIAN_FRONTEND=noninteractive apt-get install -y "$@" 2>/dev/null; then
      return 0
    fi
    echo "apt-get install failed (attempt $i/$retries), retrying in 10s..."
    sleep 10
  done
  echo "ERROR: apt-get install failed after $retries attempts"
  return 1
}

apt_get_update() {
  local retries=30
  for i in $(seq 1 $retries); do
    if apt-get update -y 2>/dev/null; then
      return 0
    fi
    echo "apt-get update failed (attempt $i/$retries), retrying in 10s..."
    sleep 10
  done
  return 1
}

# Wait for initial cloud-init apt to finish
echo "Waiting for cloud-init apt operations..."
sleep 30

# ---------- Install Grafana ----------
apt_get_update
apt_get_install apt-transport-https software-properties-common wget python3
wget -q -O /usr/share/keyrings/grafana.key https://apt.grafana.com/gpg.key
echo "deb [signed-by=/usr/share/keyrings/grafana.key] https://apt.grafana.com stable main" \
  > /etc/apt/sources.list.d/grafana.list
apt_get_update
apt_get_install grafana

# ---------- Provision datasources (infrastructure concern, stays here) ----------
cat > /etc/grafana/provisioning/datasources/datasources.yaml <<EOF
apiVersion: 1
datasources:
  - name: Prometheus
    type: prometheus
    access: proxy
    url: http://${k3s_server_ip}:30090
    isDefault: true
    editable: true
  - name: Loki
    type: loki
    access: proxy
    url: http://${k3s_server_ip}:30100
    isDefault: false
    editable: true
    jsonData:
      maxLines: 1000
EOF

# ---------- Start Grafana ----------
systemctl daemon-reload
systemctl enable grafana-server
systemctl start grafana-server

# ---------- Wait for readiness (datasources provisioned) ----------
echo "Waiting for Grafana to start..."
for i in $(seq 1 60); do
  if curl -s -o /dev/null -w '%%{http_code}' http://localhost:3000/api/health | grep -q 200; then
    echo "Grafana health check passed"
    break
  fi
  sleep 5
done

for i in $(seq 1 30); do
  if curl -s -u admin:admin http://localhost:3000/api/datasources | grep -q "prometheus"; then
    echo "Datasources provisioned"
    break
  fi
  sleep 2
done

# Dashboards are deployed separately by the grafana-dashboards Terraform module.
echo "Grafana instance setup complete - dashboards will be deployed via terraform module"

IMDS_TOKEN=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" \
  -H "X-aws-ec2-metadata-token-ttl-seconds: 300")
MY_IP=$(curl -s -H "X-aws-ec2-metadata-token: $IMDS_TOKEN" \
  http://169.254.169.254/latest/meta-data/public-ipv4 || echo "unknown")
echo "Grafana accessible at http://$MY_IP:3000"
echo "Default credentials: admin / admin"
