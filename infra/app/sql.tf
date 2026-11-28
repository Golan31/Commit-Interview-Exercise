resource "random_password" "db" {
  length           = 32
  special          = true
  override_special = "-_"
}

resource "google_sql_database_instance" "app" {
  name             = "meridian-postgres"
  region           = var.region
  database_version = "POSTGRES_16"

  deletion_protection = false

  settings {
    # Postgres 16 defaults to Enterprise Plus, which rejects shared-core tiers.
    # Enterprise is what makes db-f1-micro, the smallest PSC-capable tier, valid.
    edition           = "ENTERPRISE"
    tier              = "db-f1-micro"
    availability_type = "ZONAL"
    disk_type         = "PD_SSD"
    disk_size         = 10
    disk_autoresize   = true
    # Bound cost if the disk grows. disk_size is ignored after create so
    # autoresize does not force Terraform to recreate the instance.
    disk_autoresize_limit = 20

    deletion_protection_enabled = false

    backup_configuration {
      enabled                        = true
      point_in_time_recovery_enabled = false
      location                       = var.region

      backup_retention_settings {
        retained_backups = 7
        retention_unit   = "COUNT"
      }
    }

    ip_configuration {
      # Public IP stays off. The Execute SQL data API is left at its default,
      # which does not expose the instance on the internet.
      ipv4_enabled = false
      ssl_mode     = "ENCRYPTED_ONLY"

      psc_config {
        psc_enabled               = true
        allowed_consumer_projects = [data.google_project.this.project_id]
      }
    }

    user_labels = {
      app = "meridian"
    }
  }

  timeouts {
    create = "40m"
    update = "40m"
    delete = "40m"
  }

  depends_on = [google_project_service.app]

  lifecycle {
    ignore_changes = [settings[0].disk_size]
  }
}

resource "google_sql_database" "app" {
  name     = local.db_name
  instance = google_sql_database_instance.app.name
}

resource "google_sql_user" "app" {
  name     = local.db_user
  instance = google_sql_database_instance.app.name
  password = random_password.db.result
}

resource "google_storage_bucket" "db_bootstrap" {
  name                        = "meridian-db-bootstrap-${var.project_id}"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = true

  depends_on = [google_project_service.app]
}

resource "google_storage_bucket_object" "grant" {
  name    = "grant.sql"
  bucket  = google_storage_bucket.db_bootstrap.name
  content = file("${path.module}/../../db/grant.sql")
}

resource "google_project_service_identity" "sql" {
  provider = google-beta
  project  = var.project_id
  service  = "sqladmin.googleapis.com"

  depends_on = [google_project_service.app]
}

# Cloud SQL import uses the per-instance service account, not the project service agent.
resource "google_storage_bucket_iam_member" "sql_import" {
  for_each = toset([
    "roles/storage.objectViewer",
    "roles/storage.legacyBucketReader",
  ])

  bucket = google_storage_bucket.db_bootstrap.name
  role   = each.value
  member = "serviceAccount:${google_sql_database_instance.app.service_account_email_address}"
}

# PostgreSQL 15+ does not let a new user create objects in schema public.
# The import runs through the Cloud SQL Admin API as the built-in postgres
# user, so the application user can migrate without a public IP or a laptop path.
resource "terraform_data" "db_grant" {
  depends_on = [
    google_sql_database.app,
    google_sql_user.app,
    google_storage_bucket_object.grant,
    google_storage_bucket_iam_member.sql_import,
  ]

  triggers_replace = filemd5("${path.module}/../../db/grant.sql")

  provisioner "local-exec" {
    command = "gcloud sql import sql ${google_sql_database_instance.app.name} gs://${google_storage_bucket.db_bootstrap.name}/${google_storage_bucket_object.grant.name} --database=${local.db_name} --user=postgres --project=${var.project_id} --quiet"
    environment = {
      CLOUDSDK_CORE_DISABLE_PROMPTS = "1"
    }
  }
}
