
resource "azurerm_virtual_network" "mysql_poland" {
  name                = "vnet-mysql-pl-${var.suffix}"
  location            = "polandcentral"
  resource_group_name = azurerm_resource_group.main.name
  address_space       = ["10.90.0.0/16"]
  tags                = local.tags
}

resource "azurerm_subnet" "mysql_poland" {
  name                 = "snet-mysql"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.mysql_poland.name
  address_prefixes     = ["10.90.1.0/24"]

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

resource "azurerm_virtual_network_peering" "france_to_poland" {
  name                         = "france-to-poland"
  resource_group_name          = azurerm_resource_group.main.name
  virtual_network_name         = azurerm_virtual_network.main.name
  remote_virtual_network_id    = azurerm_virtual_network.mysql_poland.id
  allow_virtual_network_access = true
}

resource "azurerm_virtual_network_peering" "poland_to_france" {
  name                         = "poland-to-france"
  resource_group_name          = azurerm_resource_group.main.name
  virtual_network_name         = azurerm_virtual_network.mysql_poland.name
  remote_virtual_network_id    = azurerm_virtual_network.main.id
  allow_virtual_network_access = true
}

resource "azurerm_private_dns_zone_virtual_network_link" "mysql_poland" {
  name                  = "mysql-poland-link"
  resource_group_name   = azurerm_resource_group.main.name
  private_dns_zone_name = azurerm_private_dns_zone.mysql.name
  virtual_network_id    = azurerm_virtual_network.mysql_poland.id
}

