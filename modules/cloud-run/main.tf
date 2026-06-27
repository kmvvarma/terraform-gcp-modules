# ── Cloud Run Module ───────────────────────────────────────────────────────
# Private Cloud Run service with VPC connector, IAM, and Cloud Armor support.

variable "project_id"        { type = string }
variable "service_name"      { type = string }
variable "region"            { type = string; default = "us-central1" }
variable "image"             { type = string }
variable "service_account"   { type = string }
variable "vpc_connector"     { type = string; default = null }
variable "allow_unauthenticated" { type = bool; default = false }
variable "min_instances"     { type = number; default = 0 }
variable "max_instances"     { type = number; default = 10 }
variable "cpu"               { type = string; default = "1000m" }
variable "memory"            { type = string; default = "512Mi" }
variable "concurrency"       { type = number; default = 80 }
variable "timeout_seconds"   { type = number; default = 300 }
variable "env_vars"          { type = map(string); default = {} }
variable "secret_env_vars" {
  type = list(object({
    name       = string
    secret     = string
    version    = string
  }))
  default = []
}
variable "tags" { type = map(string); default = {} }

resource "google_cloud_run_v2_service" "this" {
  project  = var.project_id
  name     = var.service_name
  location = var.region
  ingress  = var.vpc_connector != null ? "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER" : "INGRESS_TRAFFIC_ALL"

  template {
    service_account = var.service_account

    scaling {
      min_instance_count = var.min_instances
      max_instance_count = var.max_instances
    }

    dynamic "vpc_access" {
      for_each = var.vpc_connector != null ? [1] : []
      content {
        connector = var.vpc_connector
        egress    = "ALL_TRAFFIC"
      }
    }

    containers {
      image = var.image

      resources {
        limits = {
          cpu    = var.cpu
          memory = var.memory
        }
        cpu_idle          = true
        startup_cpu_boost = true
      }

      dynamic "env" {
        for_each = var.env_vars
        content {
          name  = env.key
          value = env.value
        }
      }

      dynamic "env" {
        for_each = var.secret_env_vars
        content {
          name = env.value.name
          value_source {
            secret_key_ref {
              secret  = env.value.secret
              version = env.value.version
            }
          }
        }
      }

      startup_probe {
        http_get { path = "/healthz" }
        initial_delay_seconds = 5
        timeout_seconds       = 3
        period_seconds        = 10
        failure_threshold     = 3
      }

      liveness_probe {
        http_get { path = "/healthz" }
        initial_delay_seconds = 15
        timeout_seconds       = 3
        period_seconds        = 30
      }
    }

    timeout = "${var.timeout_seconds}s"
    max_instance_request_concurrency = var.concurrency
  }

  labels = var.tags
}

resource "google_cloud_run_v2_service_iam_member" "public" {
  count    = var.allow_unauthenticated ? 1 : 0
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.this.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

output "service_url"  { value = google_cloud_run_v2_service.this.uri }
output "service_name" { value = google_cloud_run_v2_service.this.name }
output "service_id"   { value = google_cloud_run_v2_service.this.id }
