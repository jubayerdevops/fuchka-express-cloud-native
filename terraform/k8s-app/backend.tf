# Tier 2: Django backend. Probes on /api/health/, requests/limits, HPA 2-5 pods at 70% CPU.

resource "kubernetes_deployment_v1" "backend" {
  metadata {
    name      = "backend"
    namespace = kubernetes_namespace_v1.shop.metadata[0].name
    labels    = merge(local.labels, { "app.kubernetes.io/name" = "backend" })
  }

  # Jenkins checks the rollout itself (kubectl rollout status) and runs
  # kubectl rollout undo when it fails, so Terraform must not block on it.
  wait_for_rollout = false

  spec {
    replicas               = 2 # starting point; the HPA owns the number afterwards
    revision_history_limit = 5 # old ReplicaSets kept for kubectl rollout undo

    selector {
      match_labels = { "app.kubernetes.io/name" = "backend" }
    }

    strategy {
      type = "RollingUpdate"
      rolling_update {
        max_surge       = "1"
        max_unavailable = "0" # never remove a working pod before the new one is ready
      }
    }

    template {
      metadata {
        labels = merge(local.labels, { "app.kubernetes.io/name" = "backend" })
      }

      spec {
        container {
          name              = "backend"
          image             = local.backend_image
          image_pull_policy = "IfNotPresent"

          port {
            container_port = 8000
          }

          env_from {
            config_map_ref {
              name = kubernetes_config_map_v1.app.metadata[0].name
            }
          }
          env {
            name = "DB_PASSWORD"
            value_from {
              secret_key_ref {
                name = kubernetes_secret_v1.db.metadata[0].name
                key  = "password"
              }
            }
          }
          env {
            name  = "APP_VERSION"
            value = var.image_tag
          }

          resources {
            requests = {
              cpu    = "100m"
              memory = "128Mi"
            }
            limits = {
              cpu    = "500m"
              memory = "256Mi"
            }
          }

          # Ready = can answer AND reach Postgres -> only then it receives traffic
          readiness_probe {
            http_get {
              path = "/api/broken/" # S9 rollback demo: this path does not exist, pods never become Ready
              port = 8000
            }
            initial_delay_seconds = 10
            period_seconds        = 5
            timeout_seconds       = 3
            failure_threshold     = 3
          }

          # Alive = the process still answers; restarted after ~30 s of failures
          liveness_probe {
            http_get {
              path = "/api/health/"
              port = 8000
            }
            initial_delay_seconds = 30
            period_seconds        = 10
            timeout_seconds       = 3
            failure_threshold     = 3
          }
        }
      }
    }
  }

  lifecycle {
    # The HPA changes the replica count; Terraform must not fight it
    ignore_changes = [spec[0].replicas]
  }

  depends_on = [kubernetes_stateful_set_v1.postgres]
}

resource "kubernetes_service_v1" "backend" {
  metadata {
    name      = "backend"
    namespace = kubernetes_namespace_v1.shop.metadata[0].name
    labels    = merge(local.labels, { "app.kubernetes.io/name" = "backend" })
  }

  spec {
    type     = "ClusterIP"
    selector = { "app.kubernetes.io/name" = "backend" }

    port {
      name        = "http"
      port        = 8000
      target_port = 8000
    }
  }
}

resource "kubernetes_horizontal_pod_autoscaler_v2" "backend" {
  metadata {
    name      = "backend"
    namespace = kubernetes_namespace_v1.shop.metadata[0].name
    labels    = local.labels
  }

  spec {
    min_replicas = 2
    max_replicas = 5

    scale_target_ref {
      api_version = "apps/v1"
      kind        = "Deployment"
      name        = kubernetes_deployment_v1.backend.metadata[0].name
    }

    metric {
      type = "Resource"
      resource {
        name = "cpu"
        target {
          type                = "Utilization"
          average_utilization = 70
        }
      }
    }
  }
}
