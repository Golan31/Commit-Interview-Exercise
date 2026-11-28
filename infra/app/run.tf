locals {
  db_password_secret = "${google_secret_manager_secret.db_password.id}/versions/latest"
  api_token_secret   = "${google_secret_manager_secret.api_token.id}/versions/latest"

  # Names of the secrets, not their values. The process reads them on each request.
  runtime_env = {
    CANDIDATE_NAME     = var.candidate_name
    GIT_COMMIT         = var.git_commit
    REGION             = var.region
    DB_HOST            = google_compute_address.sql.address
    DB_PORT            = "5432"
    DB_NAME            = local.db_name
    DB_USER            = local.db_user
    DB_PASSWORD_SECRET = local.db_password_secret
    API_TOKEN_SECRET   = local.api_token_secret
  }

  migrate_env = {
    DB_HOST            = google_compute_address.sql.address
    DB_PORT            = "5432"
    DB_NAME            = local.db_name
    DB_USER            = local.db_user
    DB_PASSWORD_SECRET = local.db_password_secret
  }
}

resource "google_cloud_run_v2_service" "api" {
  name                = "meridian-api"
  location            = var.region
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = false

  template {
    service_account                  = google_service_account.runtime.email
    timeout                          = "60s"
    max_instance_request_concurrency = 4
    execution_environment            = "EXECUTION_ENVIRONMENT_GEN2"

    scaling {
      min_instance_count = 0
      max_instance_count = 2
    }

    vpc_access {
      egress = "PRIVATE_RANGES_ONLY"
      network_interfaces {
        network    = google_compute_network.app.name
        subnetwork = google_compute_subnetwork.app.name
      }
    }

    containers {
      image = local.image

      ports {
        container_port = 8080
      }

      resources {
        startup_cpu_boost = true
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
      }

      # TCP probe only. An HTTP probe on /health would hide a failed live check
      # behind a restarted container.
      startup_probe {
        tcp_socket {
          port = 8080
        }
        initial_delay_seconds = 0
        timeout_seconds       = 1
        period_seconds        = 3
        failure_threshold     = 20
      }

      dynamic "env" {
        for_each = local.runtime_env
        content {
          name  = env.key
          value = env.value
        }
      }
    }
  }

  depends_on = [
    terraform_data.image,
    google_compute_forwarding_rule.sql,
    google_secret_manager_secret_version.db_password,
    google_secret_manager_secret_version.api_token,
    google_secret_manager_secret_iam_member.runtime_db,
    google_secret_manager_secret_iam_member.runtime_token,
    google_project_iam_member.cloudsql_client,
    google_project_iam_member.run_network_user,
    google_artifact_registry_repository_iam_member.run_reader,
  ]
}

resource "google_cloud_run_v2_service_iam_member" "public" {
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.api.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

resource "google_cloud_run_v2_job" "migrate" {
  name                = "meridian-migrate"
  location            = var.region
  deletion_protection = false

  template {
    template {
      service_account       = google_service_account.migrate.email
      timeout               = "120s"
      max_retries           = 1
      execution_environment = "EXECUTION_ENVIRONMENT_GEN2"

      vpc_access {
        egress = "PRIVATE_RANGES_ONLY"
        network_interfaces {
          network    = google_compute_network.app.name
          subnetwork = google_compute_subnetwork.app.name
        }
      }

      containers {
        image   = local.image
        command = ["python", "migrate.py"]

        resources {
          limits = {
            cpu    = "1"
            memory = "512Mi"
          }
        }

        dynamic "env" {
          for_each = local.migrate_env
          content {
            name  = env.key
            value = env.value
          }
        }
      }
    }
  }

  depends_on = [
    terraform_data.image,
    google_compute_forwarding_rule.sql,
    google_secret_manager_secret_version.db_password,
    google_secret_manager_secret_iam_member.migrate_db,
    google_project_iam_member.cloudsql_client,
    google_project_iam_member.run_network_user,
  ]
}

resource "terraform_data" "migrate" {
  depends_on = [
    google_cloud_run_v2_job.migrate,
    terraform_data.db_grant,
  ]

  triggers_replace = var.git_commit

  provisioner "local-exec" {
    command = "gcloud run jobs execute meridian-migrate --region=${var.region} --project=${var.project_id} --wait"
    environment = {
      CLOUDSDK_CORE_DISABLE_PROMPTS = "1"
    }
  }
}
