
output "resource_group_name" {
  value = azurerm_resource_group.main.name
}

output "container_apps_environment" {
  value = azurerm_container_app_environment.main.name
}

output "mysql_server_fqdn" {
  value = var.enable_mysql ? azurerm_mysql_flexible_server.glpi[0].fqdn : null
}

output "mysql_database_name" {
  value = var.enable_mysql ? azurerm_mysql_flexible_database.glpi[0].name : null
}

output "glpi_container_app_name" {
  value = var.deploy_glpi && var.enable_mysql ? azurerm_container_app.glpi[0].name : null
}

output "glpi_url" {
  value = var.deploy_glpi && var.enable_mysql && var.expose_glpi ? "https://${azurerm_container_app.glpi[0].ingress[0].fqdn}" : null
}

output "dashboard_url" {
  value = var.deploy_dashboard ? "https://${azurerm_container_app.dashboard[0].ingress[0].fqdn}" : null
}

output "reports_storage_account" {
  value = azurerm_storage_account.reports.name
}

output "reports_storage_id" {
  value = azurerm_storage_account.reports.id
}

output "reports_blob_container" {
  value = azurerm_storage_container.security_reports.name
}

output "glpi_files_storage_account" {
  value = azurerm_storage_account.files.name
}

output "dashboard_identity_id" {
  value = var.deploy_dashboard ? azurerm_container_app.dashboard[0].identity[0].principal_id : null
}
