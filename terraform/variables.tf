variable "subscription_id" {
  description = "Azure for Students subscription ID"
  type        = string
}

variable "location" {
  description = "Azure region for the project"
  type        = string
  default     = "francecentral"
}

variable "suffix" {
  description = "Globally unique 6-10 character lowercase alphanumeric suffix"
  type        = string
  validation {
    condition     = can(regex("^[a-z0-9]{6,10}$", var.suffix))
    error_message = "Use 6-10 lowercase letters or digits for suffix."
  }
}

variable "mysql_admin_password" {
  description = "Secret for the managed MySQL administrator; never commit it"
  type        = string
  sensitive   = true
  default     = null
}

variable "deploy_glpi" {
  description = "Enable only after MySQL TLS and GLPI bootstrap are ready"
  type        = bool
  default     = false
}

variable "expose_glpi" {
  description = "Keep false until GLPI is installed and secured"
  type        = bool
  default     = false
}

variable "glpi_image" {
  description = "Approved immutable Docker Hub tag, e.g. username/devsecops-glpi:<commit_sha>"
  type        = string
  default     = ""
}

variable "glpi_db_user" {
  description = "Dedicated application DB user, to be created in the bootstrap step"
  type        = string
  default     = "glpiapp"
}

variable "glpi_db_password" {
  description = "Dedicated application DB password; only required when deploy_glpi=true"
  type        = string
  sensitive   = true
  default     = null
}

variable "deploy_dashboard" {
  description = "Enable after our dashboard image is built and published"
  type        = bool
  default     = false
}

variable "dashboard_image" {
  description = "Approved Docker Hub image for the dashboard"
  type        = string
  default     = ""
}
variable "enable_mysql" {
  description = "Enable MySQL after Azure regional access is resolved"
  type        = bool
  default     = false
}
variable "dashboard_password_sha256" {
  type      = string
  sensitive = true
}