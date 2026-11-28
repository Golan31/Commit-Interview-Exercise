terraform {
  required_version = ">= 1.6.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }

  # The bucket is created by this root. First run:
  #   terraform init -backend=false
  #   terraform apply
  #   terraform init -migrate-state -force-copy
  # After that, this root's state lives in the bucket too.
  backend "gcs" {
    bucket = "meridian-tfstate-commit-interview-exercise"
    prefix = "bootstrap"
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}
