# terraform-gcp-modules

Reusable, security-hardened Terraform modules for GCP. Drop these into any project to get production-ready Cloud Run, Cloud SQL, Artifact Registry, and Secret Manager without reinventing the wheel.

## Modules

| Module | What it creates |
|---|---|
| `cloud-run` | Private Cloud Run v2 service with VPC connector, health checks, secret injection, Workload Identity |
| `cloud-sql` | Private PostgreSQL with no public IP, CMEK, HA, PITR, audit logging, PSA |
| `artifact-registry` | Docker/Python/npm registry with CMEK and IAM |
| `secret-manager` | Secrets with CMEK, multi-region replication, and SA accessor bindings |

## Usage

```hcl
module "api" {
  source = "github.com/kmvvarma/terraform-gcp-modules//modules/cloud-run"

  project_id      = "my-project"
  service_name    = "api"
  image           = "us-central1-docker.pkg.dev/my-project/repo/api:latest"
  service_account = google_service_account.api.email
  vpc_connector   = google_vpc_access_connector.this.id
  min_instances   = 1
  max_instances   = 20
}
```

## Security defaults

All modules ship with secure defaults: no public IPs, CMEK where supported, audit logging enabled, least-privilege IAM. Override only what you need.

## Tech stack
Terraform >= 1.5, Google Cloud provider ~> 5.0
