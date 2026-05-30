## ============================================================
## Grafana dashboard deployment — decoupled from EC2 user-data.
##
## - Community dashboards (15760, 1860) are downloaded fresh on each apply.
## - Any change to the community_dashboards map triggers re-upload via
##   the Grafana HTTP API over SSH (no EC2 replacement).
## - To add a local dashboard, create a ./dashboards/ folder, drop JSON
##   into it, and re-add fileset/file-provisioner logic.
## ============================================================

locals {
  # Community dashboards to import from grafana.com (by ID).
  # Add new local dashboards by declaring them here alongside a file,
  # or by creating a ./dashboards/ folder and re-introducing a fileset().
  community_dashboards = {
    "k8s-cluster.json"        = "15760"
    "node-exporter-full.json" = "1860"
  }

  # Hash everything that matters so we re-run when content changes
  content_hash = sha256(join("", [for _, id in local.community_dashboards : id]))
}

resource "null_resource" "dashboards" {
  triggers = {
    content_hash = local.content_hash
    # Re-run if the target instance changes (e.g., after a replace)
    grafana_host        = var.grafana_public_ip
    grafana_instance_id = var.grafana_instance_id
  }

  connection {
    type        = "ssh"
    host        = var.grafana_public_ip
    user        = "ubuntu"
    private_key = var.ssh_private_key
    timeout     = "5m"
  }

  # Drop each local dashboard into /tmp on the instance
  # (No local dashboards currently — add provisioner "file" blocks here as needed)

  provisioner "remote-exec" {
    inline = [
      "set -e",
      "echo 'Waiting for Grafana API...'",
      "for i in $(seq 1 60); do curl -sf http://localhost:3000/api/health >/dev/null && break; sleep 5; done",
      "curl -sf http://localhost:3000/api/health >/dev/null || { echo 'Grafana API not ready'; exit 1; }",

      # Remove any file-based dashboard provisioning from older instance setups.
      # If dashboards exist on disk, Grafana considers them 'provisioned' and
      # rejects API writes with 'Cannot save provisioned dashboard'.
      "sudo rm -f /etc/grafana/provisioning/dashboards/default.yaml",
      "sudo rm -rf /var/lib/grafana/dashboards",
      "sudo systemctl reload grafana-server 2>/dev/null || sudo systemctl restart grafana-server",
      "for i in $(seq 1 30); do curl -sf http://localhost:3000/api/health >/dev/null && break; sleep 2; done",

      # Clean up dashboards that used to be managed here but were removed from the repo.
      # Add UIDs to this list when retiring dashboards.
      "for uid in vpn-network-monitor; do",
      "  echo \"Ensuring dashboard uid=$uid is removed\";",
      "  curl -s -X DELETE -u admin:admin \"http://localhost:3000/api/dashboards/uid/$uid\" >/dev/null || true;",
      "done",

      # Look up the UID of the provisioned Prometheus datasource so we can
      # wire it into every community dashboard we import.
      "PROM_UID=$(curl -sf -u admin:admin http://localhost:3000/api/datasources/name/Prometheus | python3 -c 'import sys,json; print(json.load(sys.stdin)[\"uid\"])')",
      "echo \"Prometheus datasource UID: $PROM_UID\"",

      # Download + import community dashboards via the /api/dashboards/import
      # endpoint, which resolves __inputs placeholders to real datasources.
      "import_community() {",
      "  local dash_id=$1;",
      "  echo \"Importing community dashboard $dash_id\";",
      "  local rev=$(curl -sf \"https://grafana.com/api/dashboards/$dash_id\" | python3 -c 'import sys,json; print(json.load(sys.stdin)[\"revision\"])');",
      "  curl -sf \"https://grafana.com/api/dashboards/$dash_id/revisions/$rev/download\" -o /tmp/community-$dash_id.json;",
      "  local uid=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get(\"uid\",\"\"))' /tmp/community-$dash_id.json);",
      "  if [ -n \"$uid\" ]; then",
      "    echo \"  removing any existing dashboard with uid=$uid\";",
      "    curl -s -X DELETE -u admin:admin \"http://localhost:3000/api/dashboards/uid/$uid\" >/dev/null || true;",
      "  fi;",
      "  python3 -c '",
      "import json, sys",
      "prom_uid = sys.argv[2]",
      "d = json.load(open(sys.argv[1]))",
      "d.pop(\"id\", None)",
      "# Build the inputs array that /api/dashboards/import uses to resolve",
      "# __inputs placeholders (datasource variables like DS_PROMETHEUS).",
      "inputs = []",
      "for inp in d.get(\"__inputs\", []):",
      "    if inp.get(\"type\") == \"datasource\":",
      "        inputs.append({",
      "            \"name\":     inp[\"name\"],",
      "            \"type\":     inp[\"type\"],",
      "            \"pluginId\": inp.get(\"pluginId\", \"prometheus\"),",
      "            \"value\":    prom_uid",
      "        })",
      "payload = {\"dashboard\": d, \"overwrite\": True, \"inputs\": inputs, \"folderId\": 0}",
      "print(json.dumps(payload))",
      "' /tmp/community-$dash_id.json \"$PROM_UID\" > /tmp/community-$dash_id-payload.json;",
      "  RESP=$(curl -s -X POST http://localhost:3000/api/dashboards/import -H 'Content-Type: application/json' -u admin:admin --data @/tmp/community-$dash_id-payload.json);",
      "  echo \"  -> $RESP\";",
      "  echo \"$RESP\" | grep -q '\"imported\"\\|\"pluginId\"\\|\"slug\"' || { echo \"Community dashboard $dash_id import failed\"; exit 1; };",
      "  rm -f /tmp/community-$dash_id.json /tmp/community-$dash_id-payload.json;",
      "}",
      "import_community 15760",
      "import_community 1860",

      "echo 'All dashboards deployed'"
    ]
  }
}

# ============================================================
# Service Account — for programmatic agents calling the Grafana API
# ============================================================

resource "grafana_service_account" "aws_devops_agent" {
  name        = "aws-devops-agent"
  role        = "Viewer"
  is_disabled = false

  # Ensure Grafana is up and dashboards provisioning has run before we hit the API
  depends_on = [null_resource.dashboards]

  # Force recreation when the Grafana instance is replaced — the old service
  # account no longer exists in the new instance's database.
  lifecycle {
    replace_triggered_by = [null_resource.dashboards.id]
  }
}

resource "grafana_service_account_token" "aws_devops_agent" {
  name               = "aws-devops-agent-token"
  service_account_id = grafana_service_account.aws_devops_agent.id
  # No seconds_to_live => token does not expire

  lifecycle {
    replace_triggered_by = [grafana_service_account.aws_devops_agent.id]
  }
}
