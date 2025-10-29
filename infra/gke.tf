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

# 3. El Clúster de GKE (Plano de control) - MODO STANDARD
resource "google_container_cluster" "primary" {
  name     = "gke-autoscaling-cluster"
  location = var.gcp_region
  network  = google_compute_network.vpc_network.id
  subnetwork = google_compute_subnetwork.vpc_subnet.id
  node_pool {
    name       = "primary-node-pool"
    node_count = 1

    # Tu configuración de autoescalado
    autoscaling {
      min_node_count = 1
      max_node_count = 4
    }

    # Tu configuración de VM
    node_config {
      machine_type = "e2-medium"
      oauth_scopes = [
        "https://www.googleapis.com/auth/cloud-platform"
      ]
      disk_type = "pd-standard"
      disk_size_gb = 30
    }
  }

  depends_on          = [google_project_service.gke_api]
  deletion_protection = false
}