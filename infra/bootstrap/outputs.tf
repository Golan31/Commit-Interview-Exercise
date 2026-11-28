output "state_bucket" {
  description = "GCS bucket holding Terraform state."
  value       = google_storage_bucket.state.name
}

output "deployer_email" {
  description = "Service account GitHub Actions assumes."
  value       = google_service_account.deployer.email
}

output "workload_identity_provider" {
  description = "Full provider resource name for google-github-actions/auth."
  value       = google_iam_workload_identity_pool_provider.github.name
}

output "project_number" {
  value = data.google_project.this.number
}
