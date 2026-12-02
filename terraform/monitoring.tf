resource "azurerm_log_analytics_workspace" "monitoring" {
  name                = "law-dsoc-${var.suffix}"
  location            = "francecentral"
  resource_group_name = azurerm_resource_group.main.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  daily_quota_gb      = 0.1
  tags                = local.tags
}

resource "azurerm_monitor_diagnostic_setting" "container_logs" {
  name                       = "dsoc-container-logs"
  target_resource_id         = azurerm_container_app_environment.main.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.monitoring.id


  enabled_log {
    category = "ContainerAppConsoleLogs"
  }

  enabled_log {
    category = "ContainerAppSystemLogs"
  }
}

resource "azurerm_role_assignment" "dashboard_glpi_monitor" {
  count                = var.deploy_dashboard && length(azurerm_container_app.glpi) > 0 ? 1 : 0
  scope                = azurerm_container_app.glpi[0].id
  role_definition_name = "Monitoring Reader"
  principal_id         = azurerm_container_app.dashboard[0].identity[0].principal_id
}

resource "azurerm_role_assignment" "dashboard_self_monitor" {
  count                = var.deploy_dashboard ? 1 : 0
  scope                = azurerm_container_app.dashboard[0].id
  role_definition_name = "Monitoring Reader"
  principal_id         = azurerm_container_app.dashboard[0].identity[0].principal_id
}

resource "azurerm_role_assignment" "dashboard_logs_reader" {
  count                = var.deploy_dashboard ? 1 : 0
  scope                = azurerm_log_analytics_workspace.monitoring.id
  role_definition_name = "Log Analytics Reader"
  principal_id         = azurerm_container_app.dashboard[0].identity[0].principal_id
}

output "monitoring_workspace_id" {
  value = azurerm_log_analytics_workspace.monitoring.workspace_id
}