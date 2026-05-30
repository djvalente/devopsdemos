#!/bin/bash
set -uo pipefail

# Wait for the k3s control plane to be reachable over VPN
echo "Waiting for k3s control plane at ${k3s_server_ip}:6443..."
until curl -sk --connect-timeout 5 https://${k3s_server_ip}:6443 &>/dev/null; do
  echo "Control plane not reachable yet, retrying in 15s..."
  sleep 15
done
echo "Control plane reachable."

# Install k3s agent, joining the on-prem control plane
curl -sfL https://get.k3s.io | K3S_URL="https://${k3s_server_ip}:6443" K3S_TOKEN="${k3s_token}" sh -s - agent \
  --node-label="topology.kubernetes.io/zone=cloud"

echo "Cloud k3s agent setup complete"
