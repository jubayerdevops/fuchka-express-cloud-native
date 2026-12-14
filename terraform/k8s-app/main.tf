locals {
  labels = {
    "app.kubernetes.io/part-of"    = "fuchka-express"
    "app.kubernetes.io/managed-by" = "terraform"
    "owner"                        = "jubayerdevops"
  }
  backend_image  = "${var.dockerhub_user}/tea-adda-backend:${var.image_tag}"
  frontend_image = "${var.dockerhub_user}/tea-adda-frontend:${var.image_tag}"
}

resource "kubernetes_namespace_v1" "shop" {
  metadata {
    name   = var.namespace
    labels = local.labels
  }
}

# Non-secret app settings, shared by backend, database and frontend
resource "kubernetes_config_map_v1" "app" {
  metadata {
    name      = "tea-adda-config"
    namespace = kubernetes_namespace_v1.shop.metadata[0].name
    labels    = local.labels
  }

  data = {
    DB_HOST     = "postgres"
    DB_PORT     = "5432"
    DB_NAME     = "teaadda"
    DB_USER     = "teaadda"
    SERVED_FROM = var.served_from
    # nginx in the frontend: use the cluster DNS and the backend's full service name
    NGINX_RESOLVER = "kube-dns.kube-system.svc.cluster.local"
    BACKEND_HOST   = "backend.${var.namespace}.svc.cluster.local"
  }
}

# The DB password: value from Jenkins (TF_VAR_db_password), stored only as a Kubernetes Secret
resource "kubernetes_secret_v1" "db" {
  metadata {
    name      = "tea-adda-db"
    namespace = kubernetes_namespace_v1.shop.metadata[0].name
    labels    = local.labels
  }

  type = "Opaque"
  data = {
    password = var.db_password
  }
}
