# ── Secret Manager Module ──────────────────────────────────────────────────
# Creates secrets in GCP Secret Manager with CMEK, replication policy,
# and IAM bindings.

variable "project_id"   { type = string }
variable "kms_key_name" { type = string; default = null }
variable "secrets" {
  type = list(object({
    name          = string
    initial_value = optional(string, null)
    accessors     = optional(list(string), [])   # SA emails
    labels        = optional(map(string), {})
  }))
  default = []
}
variable "replication_locations" {
  type    = list(string)
  default = ["us-central1", "us-east1"]
}
variable "tags" { type = map(string); default = {} }

resource "google_secret_manager_secret" "this" {
  for_each  = { for s in var.secrets : s.name => s }
  project   = var.project_id
  secret_id = each.key

  replication {
    user_managed {
      dynamic "replicas" {
        for_each = var.replication_locations
        content {
          location = replicas.value
          dynamic "customer_managed_encryption" {
            for_each = var.kms_key_name != null ? [1] : []
            content { kms_key_name = var.kms_key_name }
          }
        }
      }
    }
  }

  labels = merge(var.tags, each.value.labels)
}

resource "google_secret_manager_secret_version" "initial" {
  for_each    = { for s in var.secrets : s.name => s if s.initial_value != null }
  secret      = google_secret_manager_secret.this[each.key].id
  secret_data = each.value.initial_value

  lifecycle {
    ignore_changes = [secret_data]   # Don't overwrite after initial set
  }
}

resource "google_secret_manager_secret_iam_member" "accessor" {
  for_each = {
    for pair in flatten([
      for s in var.secrets : [
        for a in s.accessors : { secret = s.name, accessor = a }
      ]
    ]) : "${pair.secret}/${pair.accessor}" => pair
  }
  project   = var.project_id
  secret_id = google_secret_manager_secret.this[each.value.secret].secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${each.value.accessor}"
}

output "secret_ids" {
  value = { for k, v in google_secret_manager_secret.this : k => v.id }
}
output "secret_names" {
  value = { for k, v in google_secret_manager_secret.this : k => v.name }
}
