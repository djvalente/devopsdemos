# Deploys the application manifests to the k3s cluster via SSH + kubectl.
# Changes here only trigger a kubectl apply, not an EC2 replacement.

resource "null_resource" "app_deploy" {
  triggers = {
    manifest_hash = sha256(templatefile("${path.module}/templates/app.yaml.tpl", {
      replicas = var.replicas
    }))
  }

  connection {
    type        = "ssh"
    host        = var.k3s_server_public_ip
    user        = "ubuntu"
    private_key = var.ssh_private_key
    timeout     = "2m"
  }

  provisioner "file" {
    content = templatefile("${path.module}/templates/app.yaml.tpl", {
      replicas = var.replicas
    })
    destination = "/tmp/app.yaml"
  }

  provisioner "remote-exec" {
    inline = [
      "echo 'Waiting for k3s to be ready...'",
      "while [ ! -f /etc/rancher/k3s/k3s.yaml ]; do sleep 10; done",
      "export KUBECONFIG=/etc/rancher/k3s/k3s.yaml",
      "until kubectl get nodes 2>/dev/null | grep -q ' Ready'; do echo 'Waiting for node to be Ready...'; sleep 10; done",
      "kubectl apply -f /tmp/app.yaml",
      "kubectl rollout status deployment/onprem-web -n default --timeout=120s",
      "rm /tmp/app.yaml"
    ]
  }
}
