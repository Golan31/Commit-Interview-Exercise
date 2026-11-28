resource "google_artifact_registry_repository" "app" {
  location      = var.region
  repository_id = "meridian"
  format        = "DOCKER"
  description   = "Meridian API images"

  depends_on = [google_project_service.app]
}

resource "terraform_data" "image" {
  depends_on = [
    google_artifact_registry_repository.app,
    google_project_iam_member.builder,
    google_artifact_registry_repository_iam_member.builder,
    google_service_account_iam_member.cloudbuild_uses_builder,
  ]

  triggers_replace = var.git_commit

  provisioner "local-exec" {
    working_dir = "${path.module}/../../app"
    command     = "gcloud builds submit --project=${var.project_id} --region=${var.region} --tag=${local.image} --service-account=projects/${var.project_id}/serviceAccounts/${google_service_account.builder.email} --timeout=1200s ."
    environment = {
      CLOUDSDK_CORE_DISABLE_PROMPTS = "1"
    }
  }
}
