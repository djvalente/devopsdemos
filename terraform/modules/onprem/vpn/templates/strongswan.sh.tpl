#!/bin/bash
set -uo pipefail

# Enable IP forwarding
cat > /etc/sysctl.d/99-vpn.conf <<EOF
net.ipv4.ip_forward = 1
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
net.ipv4.conf.default.send_redirects = 0
EOF
sysctl --system || true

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

echo "Waiting for cloud-init apt operations..."
sleep 30

# Install strongSwan + AWS CLI
apt-get update -y || sleep 10 && apt-get update -y
apt_get_install strongswan strongswan-pki libcharon-extra-plugins awscli

# Enable strongSwan
systemctl enable strongswan-starter 2>/dev/null || \
systemctl enable strongswan 2>/dev/null || \
systemctl enable ipsec 2>/dev/null || true

# Poll S3 for VPN config (uploaded by Terraform after VPN connection is created)
echo "Polling S3 for VPN tunnel configuration..."
CONFIG_BUCKET="${config_bucket}"
REGION="${region}"

for i in $(seq 1 60); do
  if aws s3 cp "s3://$CONFIG_BUCKET/ipsec.conf" /etc/ipsec.conf --region "$REGION" 2>/dev/null && \
     aws s3 cp "s3://$CONFIG_BUCKET/ipsec.secrets" /etc/ipsec.secrets --region "$REGION" 2>/dev/null; then
    echo "VPN config downloaded from S3"
    chmod 600 /etc/ipsec.secrets
    ipsec restart
    sleep 5
    ipsec statusall
    echo "strongSwan configured and running"
    exit 0
  fi
  echo "Config not available yet, retrying in 15s... ($i/60)"
  sleep 15
done

echo "WARNING: Timed out waiting for VPN config in S3. strongSwan running but unconfigured."
