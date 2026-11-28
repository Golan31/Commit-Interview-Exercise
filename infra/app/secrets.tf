resource "random_password" "api_token" {
  length  = 32
  special = false
}

resource "google_secret_manager_secret" "db_password" {
  secret_id = local.secret_db

  replication {
    user_managed {
      replicas {
        location = var.region
      }
    }
  }

  depends_on = [google_project_service.app]
}

resource "google_secret_manager_secret_version" "db_password" {
  secret      = google_secret_manager_secret.db_password.id
  secret_data = random_password.db.result
}

resource "google_secret_manager_secret" "api_token" {
  secret_id = local.secret_api_token

  replication {
    user_managed {
      replicas {
        location = var.region
      }
    }
  }

  depends_on = [google_project_service.app]
}

resource "google_secret_manager_secret_version" "api_token" {
  secret = google_secret_manager_secret.api_token.id
  # Placeholder. The service reads it and does not call a third party.
  secret_data = "poc-${random_password.api_token.result}"
}
