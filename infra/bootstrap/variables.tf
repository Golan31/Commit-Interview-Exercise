variable "project_id" {
  description = "Dedicated project for the Meridian proof of concept."
  type        = string
  default     = "commit-interview-exercise"
}

variable "region" {
  description = "Single region for the slice. Frankfurt, per the assumptions."
  type        = string
  default     = "europe-west3"

  validation {
    condition     = var.region == "europe-west3"
    error_message = "This slice deploys only in europe-west3."
  }
}

variable "operator_member" {
  description = "Human who applies Terraform and can read state. Example: user:name@example.com."
  type        = string
}

variable "github_repository" {
  description = "GitHub repository allowed to assume the deployer service account, as owner/name."
  type        = string
  default     = "Golan31/Commit-Interview-Exercise"
}
