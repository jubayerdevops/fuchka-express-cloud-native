# Stack 1 of 2: the Kubernetes cluster itself (kind = Kubernetes IN Docker, on the shop VM)
# plus metrics-server, which the backend HPA needs to read CPU usage.

terraform {
  required_version = ">= 1.6"

  required_providers {
    kind = {
      source  = "tehcyx/kind"
      version = "~> 0.13"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 3.0"
    }
  }

  # Remote state in S3 + DynamoDB lock (AWS emulator on the VM, same as Module 13),
  # with its own key, separate from Module 13's "eid-rush/terraform.tfstate".
  backend "s3" {
    bucket         = "fuchka-express-tfstate"
    key            = "module14/kind-cluster/terraform.tfstate"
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

variable "cluster_name" {
  description = "kind cluster name (kube context becomes kind-<name>)"
  type        = string
  default     = "fuchka"
}

variable "kubeconfig_path" {
  description = "Where kind writes the kubeconfig"
  type        = string
  default     = "~/.kube/config"
}

variable "frontend_node_port" {
  description = "NodePort of the frontend, published on the VM so the browser can reach it"
  type        = number
  default     = 30080
}

resource "kind_cluster" "fuchka" {
  name            = var.cluster_name
  wait_for_ready  = true
  kubeconfig_path = pathexpand(var.kubeconfig_path)

  kind_config {
    kind        = "Cluster"
    api_version = "kind.x-k8s.io/v1alpha4"

    # One node keeps it light enough for the VM; it is control plane and worker at once.
    node {
      role = "control-plane"

      # kind nodes are Docker containers: publish the frontend NodePort on the VM itself
      extra_port_mappings {
        container_port = var.frontend_node_port
        host_port      = var.frontend_node_port
        listen_address = "0.0.0.0"
        protocol       = "TCP"
      }
    }
  }
}

provider "helm" {
  kubernetes = {
    host                   = kind_cluster.fuchka.endpoint
    client_certificate     = kind_cluster.fuchka.client_certificate
    client_key             = kind_cluster.fuchka.client_key
    cluster_ca_certificate = kind_cluster.fuchka.cluster_ca_certificate
  }
}

# metrics-server feeds CPU numbers to the HorizontalPodAutoscaler.
# kind's kubelets use self-signed certificates, hence --kubelet-insecure-tls (lab only).
resource "helm_release" "metrics_server" {
  name       = "metrics-server"
  repository = "https://kubernetes-sigs.github.io/metrics-server/"
  chart      = "metrics-server"
  namespace  = "kube-system"
  wait       = true
  timeout    = 300

  set = [
    {
      name  = "args[0]"
      value = "--kubelet-insecure-tls"
    }
  ]
}

output "kube_context" {
  description = "Use with kubectl --context"
  value       = "kind-${var.cluster_name}"
}

output "endpoint" {
  description = "Kubernetes API server"
  value       = kind_cluster.fuchka.endpoint
}

output "kubeconfig_path" {
  value = kind_cluster.fuchka.kubeconfig_path
}
