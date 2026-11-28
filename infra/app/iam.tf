resource "google_service_account" "runtime" {
  account_id   = "meridian-runtime"
  display_name = "Meridian API runtime"
  description  = "Cloud Run identity. Cloud SQL client and the two secrets only."
  project      = var.project_id
}

resource "google_service_account" "migrate" {
  account_id   = "meridian-migrate"
  display_name = "Meridian database migration"
  description  = "Cloud Run Job identity. Cloud SQL client and the database password only."
  project      = var.project_id
}

resource "google_service_account" "builder" {
  account_id   = "meridian-builder"
  display_name = "Meridian image builder"
  description  = "Cloud Build identity used only to push the API image. No database or secret access."
  project      = var.project_id
}

resource "google_project_iam_member" "cloudsql_client" {
  for_each = {
    runtime = google_service_account.runtime.email
    migrate = google_service_account.migrate.email
  }

  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${each.value}"
}

resource "google_secret_manager_secret_iam_member" "runtime_db" {
  project   = var.project_id
  secret_id = google_secret_manager_secret.db_password.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.runtime.email}"
}

resource "google_secret_manager_secret_iam_member" "runtime_token" {
  project   = var.project_id
  secret_id = google_secret_manager_secret.api_token.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.runtime.email}"
}

resource "google_secret_manager_secret_iam_member" "migrate_db" {
  project   = var.project_id
  secret_id = google_secret_manager_secret.db_password.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.migrate.email}"
}

resource "google_project_service_identity" "run" {
  provider = google-beta
  project  = var.project_id
  service  = "run.googleapis.com"

  depends_on = [google_project_service.app]
}

resource "google_project_iam_member" "run_network_user" {
  project = var.project_id
  role    = "roles/compute.networkUser"
  member  = "serviceAccount:${google_project_service_identity.run.email}"
}

resource "google_artifact_registry_repository_iam_member" "run_reader" {
  project    = var.project_id
  location   = var.region
  repository = google_artifact_registry_repository.app.repository_id
  role       = "roles/artifactregistry.reader"
  member     = "serviceAccount:${google_project_service_identity.run.email}"
}

resource "google_project_iam_member" "builder" {
  project = var.project_id
  role    = "roles/cloudbuild.builds.builder"
  member  = "serviceAccount:${google_service_account.builder.email}"
}

resource "google_artifact_registry_repository_iam_member" "builder" {
  project    = var.project_id
  location   = var.region
  repository = google_artifact_registry_repository.app.repository_id
  role       = "roles/artifactregistry.writer"
  member     = "serviceAccount:${google_service_account.builder.email}"
}

resource "google_project_service_identity" "cloudbuild" {
  provider = google-beta
  project  = var.project_id
  service  = "cloudbuild.googleapis.com"

  depends_on = [google_project_service.app]
}

resource "google_service_account_iam_member" "cloudbuild_uses_builder" {
  service_account_id = google_service_account.builder.name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${google_project_service_identity.cloudbuild.email}"
}
