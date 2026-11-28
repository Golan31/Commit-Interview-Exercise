data "google_project" "this" {
  project_id = var.project_id
}

locals {
  image            = "${var.region}-docker.pkg.dev/${var.project_id}/meridian/api:${var.git_commit}"
  db_name          = "meridian"
  db_user          = "meridian_app"
  psc_address      = "10.10.0.10"
  subnet_cidr      = "10.10.0.0/24"
  secret_db        = "meridian-db-password"
  secret_api_token = "meridian-api-token"
}

resource "google_project_service" "app" {
  for_each = toset([
    "compute.googleapis.com",
    "sqladmin.googleapis.com",
    "secretmanager.googleapis.com",
    "run.googleapis.com",
    "artifactregistry.googleapis.com",
    "cloudbuild.googleapis.com",
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "sts.googleapis.com",
  ])

  project            = var.project_id
  service            = each.value
  disable_on_destroy = false
}
