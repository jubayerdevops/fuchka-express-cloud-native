# Stack 2 of 2: the Tea Adda 3-tier app on the kind cluster (created by ../kind-cluster).

terraform {
  required_version = ">= 1.6"

  required_providers {
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 3.0"
    }
  }

  # Separate state key from the cluster stack and from Module 13 ("eid-rush/...")
  backend "s3" {
    bucket         = "fuchka-express-tfstate"
    key            = "module14/k8s-app/terraform.tfstate"
    region         = "ap-south-1"
    dynamodb_table = "fuchka-express-tf-locks"
    encrypt        = true

    endpoints = {
      s3       = "http://192.168.56.10:4566"
      dynamodb = "http://192.168.56.10:4566"
    }
    use_path_style              = true
    skip_credentials_validation = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_metadata_api_check     = true
    skip_s3_checksum            = true
  }
}

provider "kubernetes" {
  config_path    = pathexpand(var.kubeconfig_path)
  config_context = var.kube_context
}
