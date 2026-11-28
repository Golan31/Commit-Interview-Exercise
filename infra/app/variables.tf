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

variable "candidate_name" {
  description = "Value reported by GET /health."
  type        = string
  default     = "Golan Cohen"
}

variable "git_commit" {
  description = "Short or full SHA of the commit actually deployed. Injected into the service; not baked into source."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-f]{7,40}$", var.git_commit))
    error_message = "git_commit must be a hex git SHA."
  }
}
