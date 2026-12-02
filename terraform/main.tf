terraform {
  required_version = ">= 1.8.0"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
  backend "azurerm" {}
}

provider "azurerm" {
  features {}
  subscription_id                 = var.subscription_id
  resource_provider_registrations = "none"
}

locals {
  tags = {
    project     = "devsecops-control-center"
    environment = "student-lab"
    managed_by  = "terraform"
  }
}

# Resource group

resource "azurerm_resource_group" "main" {
  name     = "rg-dsoc-${var.suffix}"
  location = var.location
  tags     = local.tags
}

# Virtual network

resource "azurerm_virtual_network" "main" {
  name                = "vnet-dsoc-${var.suffix}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  address_space       = ["10.88.0.0/16"]
  tags                = local.tags
}

# Container Apps subnet - delegated to Microsoft.App

resource "azurerm_subnet" "aca" {
  name                 = "snet-aca"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = ["10.88.0.0/23"]
  service_endpoints    = ["Microsoft.Storage"]
  delegation {
    name = "container-apps"
    service_delegation {
      name = "Microsoft.App/environments"
      actions = [
        "Microsoft.Network/virtualNetworks/subnets/join/action"
      ]
    }
  }
}

# Private MySQL subnet

resource "azurerm_subnet" "mysql" {
  name                 = "snet-mysql"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = ["10.88.2.0/24"]
  delegation {
    name = "mysql-flexible"
    service_delegation {
      name = "Microsoft.DBforMySQL/flexibleServers"
      actions = [
        "Microsoft.Network/virtualNetworks/subnets/join/action"
      ]
    }
  }
}

# MySQL private DNS

resource "azurerm_private_dns_zone" "mysql" {
  name                = "dsoc-${var.suffix}.mysql.database.azure.com"
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "mysql" {
  name                  = "mysql-vnet-link"
  resource_group_name   = azurerm_resource_group.main.name
  private_dns_zone_name = azurerm_private_dns_zone.mysql.name
  virtual_network_id    = azurerm_virtual_network.main.id
}

# MySQL - temporarily disabled until regional access is resolved

resource "azurerm_mysql_flexible_server" "glpi" {
  count                        = var.enable_mysql ? 1 : 0
  name                         = "mysql-dsoc-pl-${var.suffix}"
  resource_group_name          = azurerm_resource_group.main.name
  location                     = "polandcentral"
  version                      = "8.0.21"
  administrator_login          = "dsocadmin"
  administrator_password       = var.mysql_admin_password
  sku_name                     = "B_Standard_B1ms"
  backup_retention_days        = 7
  delegated_subnet_id          = azurerm_subnet.mysql_poland.id
  private_dns_zone_id          = azurerm_private_dns_zone.mysql.id
  public_network_access        = "Disabled"
  geo_redundant_backup_enabled = false
  storage {
    size_gb           = 32
    auto_grow_enabled = false
  }
  tags = local.tags
  depends_on = [
    azurerm_private_dns_zone_virtual_network_link.mysql,
    azurerm_private_dns_zone_virtual_network_link.mysql_poland
  ]
}

resource "azurerm_mysql_flexible_database" "glpi" {
  count               = var.enable_mysql ? 1 : 0
  name                = "glpi"
  resource_group_name = azurerm_resource_group.main.name
  server_name         = azurerm_mysql_flexible_server.glpi[0].name
  charset             = "utf8mb4"
  collation           = "utf8mb4_unicode_ci"
}

# Azure Container Apps environment

resource "azurerm_container_app_environment" "main" {
  name                           = "aca-env-dsoc-${var.suffix}"
  resource_group_name            = azurerm_resource_group.main.name
  location                       = azurerm_resource_group.main.location
  infrastructure_subnet_id       = azurerm_subnet.aca.id
  internal_load_balancer_enabled = false
  logs_destination               = "azure-monitor"
  workload_profile {
    name                  = "Consumption"
    workload_profile_type = "Consumption"
  }
  tags = local.tags
}

# Storage for Trivy security reports

resource "azurerm_storage_account" "reports" {
  name                            = "dsocreports${var.suffix}"
  resource_group_name             = azurerm_resource_group.main.name
  location                        = azurerm_resource_group.main.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  public_network_access_enabled   = true
  # Deny by default; allow the ACA subnet and trusted Azure services.
  network_rules {
    default_action             = "Deny"
    bypass                     = ["AzureServices"]
    virtual_network_subnet_ids = [azurerm_subnet.aca.id]
  }
  tags = local.tags
}

resource "azurerm_storage_container" "security_reports" {
  name                  = "security-reports"
  storage_account_id    = azurerm_storage_account.reports.id
  container_access_type = "private"
}

# Azure Files storage

resource "azurerm_storage_account" "files" {
  name                            = "dsocfiles${var.suffix}"
  resource_group_name             = azurerm_resource_group.main.name
  location                        = azurerm_resource_group.main.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  shared_access_key_enabled       = true
  # Deny by default; allow the ACA subnet and trusted Azure services.
  network_rules {
    default_action             = "Deny"
    bypass                     = ["AzureServices"]
    virtual_network_subnet_ids = [azurerm_subnet.aca.id]
  }
  tags = local.tags
}

resource "azurerm_storage_share" "glpi" {
  for_each           = toset(["config", "files", "marketplace"])
  name               = "glpi-${each.key}"
  storage_account_id = azurerm_storage_account.files.id
  quota              = 5
}

resource "azurerm_container_app_environment_storage" "glpi" {
  for_each                     = azurerm_storage_share.glpi
  name                         = "glpi-${each.key}"
  container_app_environment_id = azurerm_container_app_environment.main.id
  account_name                 = azurerm_storage_account.files.name
  share_name                   = each.value.name
  access_key                   = azurerm_storage_account.files.primary_access_key
  access_mode                  = "ReadWrite"
}

# GLPI deployment - enabled after database bootstrap

resource "azurerm_container_app" "glpi" {
  count                        = var.deploy_glpi && var.enable_mysql ? 1 : 0
  name                         = "ca-dsoc-glpi-${var.suffix}"
  container_app_environment_id = azurerm_container_app_environment.main.id
  resource_group_name          = azurerm_resource_group.main.name
  revision_mode                = "Single"
  secret {
    name  = "db-password"
    value = var.glpi_db_password
  }
  workload_profile_name = "Consumption"
  template {
    min_replicas = 1
    max_replicas = 1
    container {
      name   = "glpi"
      image  = var.glpi_image
      cpu    = 0.5
      memory = "1Gi"
      startup_probe {
        transport               = "TCP"
        port                    = 80
        initial_delay           = 10
        interval_seconds        = 10
        timeout                 = 5
        failure_count_threshold = 120
      }

      # These require our upcoming GLPI bootstrap script
      env {
        name  = "GLPI_DB_HOST"
        value = azurerm_mysql_flexible_server.glpi[0].fqdn
      }
      env {
        name  = "GLPI_DB_NAME"
        value = azurerm_mysql_flexible_database.glpi[0].name
      }
      env {
        name  = "GLPI_DB_USER"
        value = var.glpi_db_user
      }
      env {
        name        = "GLPI_DB_PASSWORD"
        secret_name = "db-password"
      }
      volume_mounts {
        name = "glpi-config"
        path = "/var/www/glpi/config"
      }
      volume_mounts {
        name = "glpi-files"
        path = "/var/www/glpi/files"
      }
      volume_mounts {
        name = "glpi-marketplace"
        path = "/var/www/glpi/marketplace"
      }
    }
    dynamic "volume" {
      for_each = azurerm_container_app_environment_storage.glpi

      content {
        name          = "glpi-${volume.key}"
        storage_name  = volume.value.name
        storage_type  = "AzureFile"
        mount_options = "uid=33,gid=33,dir_mode=0770,file_mode=0660"
      }
    }
  }
  ingress {
    external_enabled           = var.expose_glpi
    target_port                = 80
    allow_insecure_connections = false

    ip_security_restriction {
      name             = "TemporaryAdminAccess"
      action           = "Allow"
      ip_address_range = "105.190.212.252/32"
      description      = "Temporary GLPI configuration access"
    }

    traffic_weight {
      percentage      = 100
      latest_revision = true
    }
  }
  lifecycle {
    ignore_changes = [
      template[0].container[0].image
    ]
  }
  tags = local.tags
}

# DevSecOps Control Center dashboard

resource "azurerm_container_app" "dashboard" {
  count                        = var.deploy_dashboard ? 1 : 0
  name                         = "ca-dsoc-dashboard-${var.suffix}"
  workload_profile_name        = "Consumption"
  container_app_environment_id = azurerm_container_app_environment.main.id
  resource_group_name          = azurerm_resource_group.main.name
  revision_mode                = "Single"
  identity {
    type = "SystemAssigned"
  }
  secret {
    name  = "dashboard-password-hash"
    value = var.dashboard_password_sha256
  }
  template {
    min_replicas = 0
    max_replicas = 1
    container {
      name   = "dashboard"
      image  = var.dashboard_image
      cpu    = 0.25
      memory = "0.5Gi"
      env {
        name        = "DASHBOARD_PASSWORD_SHA256"
        secret_name = "dashboard-password-hash"
      }

      env {
        name  = "REPORTS_STORAGE_ACCOUNT"
        value = azurerm_storage_account.reports.name
      }
      env {
        name  = "GLPI_RESOURCE_ID"
        value = azurerm_container_app.glpi[0].id
      }

      env {
        name  = "DASHBOARD_RESOURCE_ID"
        value = "${azurerm_resource_group.main.id}/providers/Microsoft.App/containerApps/ca-dsoc-dashboard-${var.suffix}"
      }

      env {
        name  = "LOG_ANALYTICS_WORKSPACE_ID"
        value = azurerm_log_analytics_workspace.monitoring.workspace_id
      }
      env {
        name  = "REPORTS_CONTAINER"
        value = azurerm_storage_container.security_reports.name
      }
    }
  }
  ingress {
    external_enabled           = true
    allow_insecure_connections = false
    target_port                = 8000

    ip_security_restriction {
      name             = "DashboardAdminAccess"
      action           = "Allow"
      ip_address_range = "105.190.212.252/32"
      description      = "Restricted dashboard access"
    }

    traffic_weight {
      percentage      = 100
      latest_revision = true
    }
  }
  tags = local.tags
}

# Dashboard RBAC permissions

resource "azurerm_role_assignment" "dashboard_reports_reader" {
  count                = var.deploy_dashboard ? 1 : 0
  scope                = "${azurerm_storage_account.reports.id}/blobServices/default/containers/${azurerm_storage_container.security_reports.name}"
  role_definition_name = "Storage Blob Data Reader"
  principal_id         = azurerm_container_app.dashboard[0].identity[0].principal_id
}
