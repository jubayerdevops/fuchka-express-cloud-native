# Tier 1: React + nginx frontend, reachable from the browser through a NodePort.

resource "kubernetes_deployment_v1" "frontend" {
  metadata {
    name      = "frontend"
    namespace = kubernetes_namespace_v1.shop.metadata[0].name
    labels    = merge(local.labels, { "app.kubernetes.io/name" = "frontend" })
  }

  wait_for_rollout = false

  spec {
    replicas               = 2
    revision_history_limit = 5

    selector {
      match_labels = { "app.kubernetes.io/name" = "frontend" }
    }

    strategy {
      type = "RollingUpdate"
      rolling_update {
        max_surge       = "1"
        max_unavailable = "0"
      }
    }

    template {
      metadata {
        labels = merge(local.labels, { "app.kubernetes.io/name" = "frontend" })
      }

      spec {
        container {
          name              = "frontend"
          image             = local.frontend_image
          image_pull_policy = "IfNotPresent"

          port {
            container_port = 80
          }

          # NGINX_RESOLVER + BACKEND_HOST for the nginx template
          env_from {
            config_map_ref {
              name = kubernetes_config_map_v1.app.metadata[0].name
            }
          }

          resources {
            requests = {
              cpu    = "50m"
              memory = "32Mi"
            }
            limits = {
              cpu    = "200m"
              memory = "128Mi"
            }
          }

          readiness_probe {
            http_get {
              path = "/"
              port = 80
            }
            initial_delay_seconds = 3
            period_seconds        = 5
          }

          liveness_probe {
            http_get {
              path = "/"
              port = 80
            }
            initial_delay_seconds = 10
            period_seconds        = 10
          }
        }
      }
    }
  }
}

resource "kubernetes_service_v1" "frontend" {
  metadata {
    name      = "frontend"
    namespace = kubernetes_namespace_v1.shop.metadata[0].name
    labels    = merge(local.labels, { "app.kubernetes.io/name" = "frontend" })
  }

  spec {
    type     = "NodePort"
    selector = { "app.kubernetes.io/name" = "frontend" }

    port {
      name        = "http"
      port        = 80
      target_port = 80
      node_port   = var.frontend_node_port
    }
  }
}
