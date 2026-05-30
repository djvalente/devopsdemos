#!/bin/bash
set -uo pipefail

# Wait for k3s server to be reachable
until curl -sk https://${server_ip}:6443 &>/dev/null; do
  echo "Waiting for k3s server..."
  sleep 10
done

# Install k3s agent
curl -sfL https://get.k3s.io | K3S_URL="https://${server_ip}:6443" K3S_TOKEN="${k3s_token}" sh -s - agent \
  --node-label="topology.kubernetes.io/zone=onprem"

echo "k3s agent setup complete"
