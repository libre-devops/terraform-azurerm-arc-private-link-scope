# Plan-time tests with a mocked azurerm provider: no cloud, no credentials, no features block. They
# pin the secure defaults, what the private endpoint sends, and what the outputs report.
#   terraform init -backend=false && terraform test

mock_provider "azurerm" {}

variables {
  name              = "pls-ldo-uks-tst-01"
  location          = "uksouth"
  resource_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01"
  private_endpoint = {
    subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-tst-01/subnets/snet-pep"
  }
}

run "public_access_is_off_by_default" {
  command = plan

  assert {
    condition     = azurerm_arc_private_link_scope.this.public_network_access_enabled == false
    error_message = "The scope should refuse public network access unless asked."
  }

  assert {
    condition     = azurerm_arc_private_link_scope.this.name == "pls-ldo-uks-tst-01" && azurerm_arc_private_link_scope.this.location == "uksouth"
    error_message = "The scope should take the name and region given."
  }

  assert {
    condition     = azurerm_arc_private_link_scope.this.resource_group_name == "rg-ldo-uks-tst-01"
    error_message = "The scope's resource group name should be parsed from resource_group_id."
  }

  assert {
    condition     = length(azurerm_arc_private_link_scope.this.tags) == 0
    error_message = "tags should default to none."
  }
}

run "endpoint_connects_to_hybridcompute" {
  command = plan

  assert {
    condition     = azurerm_private_endpoint.this.private_service_connection[0].subresource_names == tolist(["hybridcompute"])
    error_message = "The endpoint should connect to the scope's hybridcompute subresource."
  }

  assert {
    condition     = azurerm_private_endpoint.this.private_service_connection[0].is_manual_connection == false
    error_message = "The connection to a scope the module makes should not wait for manual approval."
  }

  assert {
    condition     = azurerm_private_endpoint.this.name == "pep-pls-ldo-uks-tst-01" && azurerm_private_endpoint.this.private_service_connection[0].name == "pep-pls-ldo-uks-tst-01"
    error_message = "The endpoint and its connection should default to pep-<scope name>."
  }

  assert {
    condition     = azurerm_private_endpoint.this.resource_group_name == "rg-ldo-uks-tst-01" && azurerm_private_endpoint.this.location == "uksouth"
    error_message = "The endpoint should default to the scope's resource group and region."
  }

  assert {
    condition     = azurerm_private_endpoint.this.subnet_id == var.private_endpoint.subnet_id
    error_message = "The endpoint should take its addresses from the subnet given."
  }

  assert {
    condition     = length(azurerm_private_endpoint.this.ip_configuration) == 0 && azurerm_private_endpoint.this.ip_version_type == null && azurerm_private_endpoint.this.custom_network_interface_name == null
    error_message = "With nothing set, Azure should assign the addresses and name the network interface, over IPv4."
  }
}

run "no_zones_and_no_zone_group_by_default" {
  command = plan

  assert {
    condition     = length(azurerm_private_dns_zone.this) == 0 && length(azurerm_private_dns_zone_virtual_network_link.this) == 0
    error_message = "No zones or links should be made unless private_dns_zones is set."
  }

  assert {
    condition     = length(azurerm_private_endpoint.this.private_dns_zone_group) == 0
    error_message = "With no zones there should be no DNS zone group."
  }

  assert {
    condition     = output.private_dns_zone_ids == {}
    error_message = "private_dns_zone_ids should be empty with no zones."
  }
}

run "endpoint_settings_are_sent" {
  command = plan

  variables {
    private_endpoint = {
      subnet_id                       = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-ukw-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-ldo-ukw-tst-01/subnets/snet-pep"
      name                            = "pep-arc-ukw-01"
      location                        = "ukwest"
      resource_group_id               = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-ukw-tst-net"
      private_service_connection_name = "psc-arc-ukw-01"
      custom_network_interface_name   = "nic-pep-arc-ukw-01"
      ip_configurations = [
        { name = "server", private_ip_address = "10.20.0.10", member_name = "HybridCompute.Server" },
        { name = "guest-config", private_ip_address = "10.20.0.11", member_name = "GuestConfig.DP" },
      ]
      ip_version_type = "IPv4"
      edge_zone       = "contosoedge"
      tags            = { owner = "network" }
      timeouts        = { create = "45m", delete = "40m" }
    }
  }

  assert {
    condition     = azurerm_private_endpoint.this.name == "pep-arc-ukw-01" && azurerm_private_endpoint.this.private_service_connection[0].name == "psc-arc-ukw-01"
    error_message = "The endpoint and connection names given should be used."
  }

  assert {
    condition     = azurerm_private_endpoint.this.location == "ukwest" && azurerm_private_endpoint.this.resource_group_name == "rg-ldo-ukw-tst-net"
    error_message = "The endpoint should go in the region and resource group given, apart from the scope."
  }

  assert {
    condition     = azurerm_arc_private_link_scope.this.location == "uksouth" && azurerm_arc_private_link_scope.this.resource_group_name == "rg-ldo-uks-tst-01"
    error_message = "The scope should stay where location and resource_group_id put it."
  }

  assert {
    condition     = azurerm_private_endpoint.this.custom_network_interface_name == "nic-pep-arc-ukw-01" && azurerm_private_endpoint.this.ip_version_type == "IPv4" && azurerm_private_endpoint.this.edge_zone == "contosoedge"
    error_message = "The network interface name, IP version and edge zone given should be sent."
  }

  assert {
    condition = (
      length(azurerm_private_endpoint.this.ip_configuration) == 2 &&
      azurerm_private_endpoint.this.ip_configuration[0].name == "server" &&
      azurerm_private_endpoint.this.ip_configuration[0].private_ip_address == "10.20.0.10" &&
      azurerm_private_endpoint.this.ip_configuration[0].member_name == "HybridCompute.Server" &&
      azurerm_private_endpoint.this.ip_configuration[1].member_name == "GuestConfig.DP"
    )
    error_message = "Each static address should be sent with its name and member."
  }

  assert {
    condition     = alltrue([for ip in azurerm_private_endpoint.this.ip_configuration : ip.subresource_name == "hybridcompute"])
    error_message = "Every static address should be for the hybridcompute subresource."
  }

  assert {
    condition     = azurerm_private_endpoint.this.tags == tomap({ owner = "network" })
    error_message = "The endpoint's own tags should win over tags."
  }

  assert {
    condition     = azurerm_private_endpoint.this.timeouts.create == "45m" && azurerm_private_endpoint.this.timeouts.delete == "40m" && azurerm_private_endpoint.this.timeouts.read == null
    error_message = "The endpoint's timeouts should be sent, with unset keys left to the provider."
  }
}

run "tags_and_timeouts_reach_the_scope" {
  command = plan

  variables {
    tags     = { environment = "tst", managed_by = "terraform" }
    timeouts = { create = "20m", update = "15m" }
  }

  assert {
    condition     = azurerm_arc_private_link_scope.this.tags == tomap({ environment = "tst", managed_by = "terraform" }) && azurerm_private_endpoint.this.tags == azurerm_arc_private_link_scope.this.tags
    error_message = "tags should reach the scope, and the endpoint when it has none of its own."
  }

  assert {
    condition     = azurerm_arc_private_link_scope.this.timeouts.create == "20m" && azurerm_arc_private_link_scope.this.timeouts.update == "15m" && azurerm_arc_private_link_scope.this.timeouts.delete == null
    error_message = "The scope's timeouts should be sent, with unset keys left to the provider."
  }
}

run "public_access_on_warns" {
  command = plan

  variables {
    public_network_access_enabled = true
  }

  assert {
    condition     = azurerm_arc_private_link_scope.this.public_network_access_enabled == true
    error_message = "public_network_access_enabled should be sent when turned on."
  }

  expect_failures = [check.public_network_access_is_off]
}

run "outputs_report_the_scope_and_endpoint" {
  command = apply

  override_resource {
    target = azurerm_arc_private_link_scope.this
    values = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.HybridCompute/privateLinkScopes/pls-ldo-uks-tst-01"
    }
  }

  override_resource {
    target = azurerm_private_endpoint.this
    values = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.Network/privateEndpoints/pep-pls-ldo-uks-tst-01"
      # A nested block's computed attributes are mocked per block, as an object.
      private_service_connection = { private_ip_address = "10.0.1.4" }
      custom_dns_configs = [
        { fqdn = "gbl.his.arc.azure.com", ip_addresses = ["10.0.1.5"] },
        { fqdn = "agentserviceapi.guestconfiguration.azure.com", ip_addresses = ["10.0.1.6"] },
      ]
      private_dns_zone_configs = [
        {
          id                  = "zone-config"
          name                = "privatelink.his.arc.azure.com"
          private_dns_zone_id = "zone"
          record_sets = [
            { name = "uksouth", type = "A", fqdn = "uksouth.privatelink.his.arc.azure.com.", ttl = 10, ip_addresses = ["10.0.1.7"] },
            { name = "gbl", type = "A", fqdn = "gbl.privatelink.his.arc.azure.com.", ttl = 10, ip_addresses = ["10.0.1.5"] },
          ]
        },
      ]
    }
  }

  assert {
    condition     = output.private_link_scope_id == "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.HybridCompute/privateLinkScopes/pls-ldo-uks-tst-01"
    error_message = "private_link_scope_id should be the scope's id, as azcmagent connect --private-link-scope takes it."
  }

  assert {
    condition     = output.private_link_scope_name == "pls-ldo-uks-tst-01" && output.private_link_scope_location == "uksouth"
    error_message = "The scope's name and region should be reported."
  }

  assert {
    condition     = output.private_endpoint_id == "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.Network/privateEndpoints/pep-pls-ldo-uks-tst-01"
    error_message = "private_endpoint_id should be the endpoint's id."
  }

  assert {
    condition     = output.private_endpoint_ip_addresses == tolist(["10.0.1.4", "10.0.1.5", "10.0.1.6", "10.0.1.7"])
    error_message = "private_endpoint_ip_addresses should gather the connection's address and those of the custom DNS configs and the zone group's records, each once, sorted."
  }

  assert {
    condition = (
      length(output.private_endpoint_custom_dns_configs) == 2 &&
      output.private_endpoint_custom_dns_configs["gbl.his.arc.azure.com"] == tolist(["10.0.1.5"]) &&
      output.private_endpoint_custom_dns_configs["agentserviceapi.guestconfiguration.azure.com"] == tolist(["10.0.1.6"])
    )
    error_message = "private_endpoint_custom_dns_configs should map each FQDN to its addresses."
  }
}
