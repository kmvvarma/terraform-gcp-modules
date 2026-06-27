# ── Cloud SQL Private Module ───────────────────────────────────────────────
# Private Cloud SQL (PostgreSQL) instance with no public IP,
# automated backups, point-in-time recovery, and Customer Managed Encryption.

variable "project_id"        { type = string }
variable "instance_name"     { type = string }
variable "region"            { type = string; default = "us-central1" }
variable "database_version"  { type = string; default = "POSTGRES_15" }
variable "tier"              { type = string; default = "db-g1-small" }
variable "network_id"        { type = string }
variable "allocated_ip_range" { type = string; default = null }
variable "databases"         { type = list(string); default = [] }
variable "users" {
  type = list(object({ name = string; password_secret = string }))
  default = []
}
variable "kms_key_name"      { type = string; default = null }
variable "deletion_protection" { type = bool; default = true }
variable "tags"              { type = map(string); default = {} }

# ── Private service access ─────────────────────────────────────────────────

resource "google_compute_global_address" "sql_psa" {
  project       = var.project_id
  name          = "${var.instance_name}-psa-range"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  prefix_length = 20
  network       = var.network_id
}

resource "google_service_networking_connection" "sql_psa" {
  network                 = var.network_id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.sql_psa.name]
}

# ── Cloud SQL Instance ─────────────────────────────────────────────────────

resource "google_sql_database_instance" "this" {
  project             = var.project_id
  name                = var.instance_name
  region              = var.region
  database_version    = var.database_version
  deletion_protection = var.deletion_protection

  encryption_key_name = var.kms_key_name

  settings {
    tier              = var.tier
    availability_type = "REGIONAL"   # HA

    ip_configuration {
      ipv4_enabled                                  = false   # No public IP
      private_network                               = var.network_id
      allocated_ip_range                            = var.allocated_ip_range
      enable_private_path_for_google_cloud_services = true
      ssl_mode                                      = "ENCRYPTED_ONLY"
    }

    backup_configuration {
      enabled                        = true
      start_time                     = "03:00"
      location                       = var.region
      point_in_time_recovery_enabled = true
      transaction_log_retention_days = 7
      backup_retention_settings {
        retained_backups = 30
        retention_unit   = "COUNT"
      }
    }

    maintenance_window {
      day          = 7   # Sunday
      hour         = 4
      update_track = "stable"
    }

    insights_config {
      query_insights_enabled  = true
      query_string_length     = 1024
      record_application_tags = true
      record_client_address   = false
    }

    database_flags {
      name  = "log_checkpoints"
      value = "on"
    }
    database_flags {
      name  = "log_connections"
      value = "on"
    }
    database_flags {
      name  = "log_disconnections"
      value = "on"
    }
    database_flags {
      name  = "log_lock_waits"
      value = "on"
    }

    user_labels = var.tags
  }

  depends_on = [google_service_networking_connection.sql_psa]
}

# ── Databases ──────────────────────────────────────────────────────────────

resource "google_sql_database" "this" {
  for_each = toset(var.databases)
  project  = var.project_id
  instance = google_sql_database_instance.this.name
  name     = each.value
}

# ── Users (passwords from Secret Manager) ─────────────────────────────────

data "google_secret_manager_secret_version" "user_passwords" {
  for_each = { for u in var.users : u.name => u }
  project  = var.project_id
  secret   = each.value.password_secret
}

resource "google_sql_user" "this" {
  for_each = { for u in var.users : u.name => u }
  project  = var.project_id
  instance = google_sql_database_instance.this.name
  name     = each.key
  password = data.google_secret_manager_secret_version.user_passwords[each.key].secret_data
}

# ── Outputs ────────────────────────────────────────────────────────────────

output "instance_name"             { value = google_sql_database_instance.this.name }
output "private_ip"                { value = google_sql_database_instance.this.private_ip_address }
output "connection_name"           { value = google_sql_database_instance.this.connection_name }
output "self_link"                 { value = google_sql_database_instance.this.self_link }
