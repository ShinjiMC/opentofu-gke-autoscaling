# 1. Habilitar la API de GKE
resource "google_project_service" "gke_api" {
  service = "container.googleapis.com"
}

# 2. La red para el clúster
resource "google_compute_network" "vpc_network" {
  name                    = "gke-vpc"
  auto_create_subnetworks = false
}

resource "google_compute_subnetwork" "vpc_subnet" {
  name          = "gke-subnet"
  ip_cidr_range = "10.10.0.0/24"
  region        = var.gcp_region
  network       = google_compute_network.vpc_network.id
}

# 3. El Clúster de GKE (Plano de control)
resource "google_container_cluster" "primary" {
  name     = "gke-autoscaling-cluster"
  location = var.gcp_region

  enable_autopilot = true
  network          = google_compute_network.vpc_network.id
  subnetwork       = google_compute_subnetwork.vpc_subnet.id

  depends_on = [google_project_service.gke_api]
  deletion_protection = false
}