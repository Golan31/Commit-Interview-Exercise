output "health_url" {
  description = "Public health endpoint."
  value       = "${google_cloud_run_v2_service.api.uri}/health"
}

output "psc_address" {
  description = "Private Service Connect endpoint the API connects to."
  value       = google_compute_address.sql.address
}

output "psc_connection_status" {
  description = "ACCEPTED means Cloud SQL took the endpoint."
  value       = google_compute_forwarding_rule.sql.psc_connection_status
}

output "image" {
  value = local.image
}
