variable "gcp_project_id" {
  description = "El ID de mi proyecto de GCP."
  type        = string
}

variable "gcp_region" {
  description = "Región donde se desplegarán los recursos."
  type        = string
  default     = "us-central1"
}