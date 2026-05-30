provider "aws" {
  alias   = "cloud"
  region  = var.cloud_region
  profile = var.cloud_profile

  default_tags {
    tags = {
      auto-delete = "no"
    }
  }
}

provider "aws" {
  alias   = "onprem"
  region  = var.onprem_region
  profile = var.onprem_profile

  default_tags {
    tags = {
      auto-delete = "no"
    }
  }
}

# Grafana provider — targets the on-prem Grafana instance via its EIP.
# Credentials use the default admin password since this is a demo environment.
provider "grafana" {
  url  = "http://${module.onprem_vpc.grafana_eip}:3000"
  auth = "admin:admin"
}
