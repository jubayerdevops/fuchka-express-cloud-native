variable "kubeconfig_path" {
  description = "kubeconfig written by the kind-cluster stack"
  type        = string
  default     = "~/.kube/config"
}

variable "kube_context" {
  description = "kube context of the kind cluster"
  type        = string
  default     = "kind-fuchka"
}

variable "namespace" {
  description = "Namespace for the shop: fuchka-<github-username>"
  type        = string
  default     = "fuchka-jubayerdevops"
}

variable "dockerhub_user" {
  description = "Docker Hub account that holds the images"
  type        = string
  default     = "jubayer254"
}

variable "image_tag" {
  description = "Image tag to deploy = git short SHA (passed by Jenkins: -var=image_tag=<sha>)"
  type        = string
}

variable "db_password" {
  description = "Postgres password. Comes from a Jenkins credential as TF_VAR_db_password, never from the repo"
  type        = string
  sensitive   = true
}

variable "served_from" {
  description = "Shown on the shop page"
  type        = string
  default     = "Kubernetes 🚀"
}

variable "frontend_node_port" {
  description = "NodePort of the frontend (published on the VM by the kind-cluster stack)"
  type        = number
  default     = 30080
}
