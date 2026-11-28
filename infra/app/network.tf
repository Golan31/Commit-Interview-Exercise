resource "google_compute_network" "app" {
  name                    = "meridian-vpc"
  auto_create_subnetworks = false
  routing_mode            = "REGIONAL"

  depends_on = [google_project_service.app]
}

resource "google_compute_subnetwork" "app" {
  name                     = "meridian-subnet"
  region                   = var.region
  network                  = google_compute_network.app.id
  ip_cidr_range            = local.subnet_cidr
  private_ip_google_access = true
}

# No firewall rules are created. The implied ingress deny stays in place, so
# nothing accepts SSH, RDP, or Postgres from the internet. Egress uses the
# implied allow. Cloud Run reaches Postgres only at the PSC address below.

resource "google_compute_address" "sql" {
  name         = "meridian-sql-psc-ip"
  region       = var.region
  address_type = "INTERNAL"
  subnetwork   = google_compute_subnetwork.app.id
  address      = local.psc_address
}

resource "google_compute_forwarding_rule" "sql" {
  name                    = "meridian-sql-psc"
  region                  = var.region
  network                 = google_compute_network.app.id
  ip_address              = google_compute_address.sql.self_link
  load_balancing_scheme   = ""
  target                  = google_sql_database_instance.app.psc_service_attachment_link
  allow_psc_global_access = false
}
