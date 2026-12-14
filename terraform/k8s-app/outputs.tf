output "namespace" {
  value = kubernetes_namespace_v1.shop.metadata[0].name
}

output "backend_image" {
  value = local.backend_image
}

output "frontend_image" {
  value = local.frontend_image
}

output "shop_url" {
  description = "Open in the browser"
  value       = "http://192.168.56.10:${var.frontend_node_port}"
}
