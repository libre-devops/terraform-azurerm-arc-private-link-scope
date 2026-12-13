# Plan-time tests of the private DNS side, with a mocked azurerm provider: zones the caller brings,
# zones the module makes and links, both together, and the DNS zone group they form.

mock_provider "azurerm" {}

variables {
  name              = "pls-ldo-uks-tst-01"
  location          = "uksouth"
  resource_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01"
  private_endpoint = {
    subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-tst-01/subnets/snet-pep"
  }
}

run "brought_zones_form_the_zone_group" {
  command = plan

  variables {
    private_dns_zone_ids = {
      "privatelink.his.arc.azure.com"            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-dns/providers/Microsoft.Network/privateDnsZones/privatelink.his.arc.azure.com"
      "privatelink.guestconfiguration.azure.com" = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-dns/providers/Microsoft.Network/privateDnsZones/privatelink.guestconfiguration.azure.com"
    }
  }

  assert {
    condition     = length(azurerm_private_dns_zone.this) == 0 && length(azurerm_private_dns_zone_virtual_network_link.this) == 0
    error_message = "Zones brought should not be made or linked again."
  }

  assert {
    condition     = length(azurerm_private_endpoint.this.private_dns_zone_group) == 1 && azurerm_private_endpoint.this.private_dns_zone_group[0].name == "default"
    error_message = "Zones should give the endpoint one DNS zone group, named default."
  }

  assert {
    condition = azurerm_private_endpoint.this.private_dns_zone_group[0].private_dns_zone_ids == tolist([
      "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-dns/providers/Microsoft.Network/privateDnsZones/privatelink.guestconfiguration.azure.com",
      "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-dns/providers/Microsoft.Network/privateDnsZones/privatelink.his.arc.azure.com",
    ])
    error_message = "The zone group should hold the zones brought, in zone name order."
  }

  assert {
    condition = (
      length(output.private_dns_zone_ids) == 2 &&
      output.private_dns_zone_ids["privatelink.his.arc.azure.com"] == var.private_dns_zone_ids["privatelink.his.arc.azure.com"] &&
      output.private_dns_zone_ids["privatelink.guestconfiguration.azure.com"] == var.private_dns_zone_ids["privatelink.guestconfiguration.azure.com"]
    )
    error_message = "private_dns_zone_ids should report the zones brought."
  }
}

run "made_zones_default_to_the_two_server_zones" {
  command = plan

  variables {
    private_dns_zones = {
      virtual_network_links = {
        hub = { virtual_network_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-tst-01" }
      }
    }
  }

  assert {
    condition     = keys(azurerm_private_dns_zone.this) == ["privatelink.guestconfiguration.azure.com", "privatelink.his.arc.azure.com"]
    error_message = "By default the module should make the his and guestconfiguration zones, not the Kubernetes one."
  }

  assert {
    condition     = alltrue([for zone in azurerm_private_dns_zone.this : zone.resource_group_name == "rg-ldo-uks-tst-01"])
    error_message = "The zones should default to the scope's resource group."
  }

  assert {
    condition     = keys(azurerm_private_dns_zone_virtual_network_link.this) == ["privatelink.guestconfiguration.azure.com|hub", "privatelink.his.arc.azure.com|hub"]
    error_message = "Each zone should be linked to the network named, one link per zone."
  }

  assert {
    condition     = alltrue([for link in azurerm_private_dns_zone_virtual_network_link.this : link.registration_enabled == false && link.name == "hub"])
    error_message = "Links should never auto-register, and should take the link's name."
  }

  assert {
    condition     = length(azurerm_private_endpoint.this.private_dns_zone_group) == 1 && length(azurerm_private_endpoint.this.private_dns_zone_group[0].private_dns_zone_ids) == 2
    error_message = "The zone group should hold both zones made."
  }

  assert {
    condition     = keys(output.private_dns_zone_ids) == ["privatelink.guestconfiguration.azure.com", "privatelink.his.arc.azure.com"]
    error_message = "private_dns_zone_ids should report the zones made."
  }

  assert {
    condition     = alltrue([for zone in azurerm_private_dns_zone.this : length(zone.soa_record) == 0 && length(zone.tags) == 0])
    error_message = "Zones should keep Azure's default SOA record, and take tags (none here)."
  }
}

run "made_zones_take_every_setting" {
  command = plan

  variables {
    tags = { environment = "tst" }
    private_dns_zones = {
      zone_names = [
        "privatelink.his.arc.azure.com",
        "privatelink.guestconfiguration.azure.com",
        "privatelink.dp.kubernetesconfiguration.azure.com",
      ]
      resource_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-dns"
      virtual_network_links = {
        hub = {
          virtual_network_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-hub"
          resolution_policy  = "NxDomainRedirect"
          timeouts           = { create = "20m" }
        }
        resolver = {
          virtual_network_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-dns"
          tags               = { role = "dns-resolver" }
        }
      }
      soa_record = { email = "hostmaster.contoso.com", ttl = 3600 }
      tags       = { owner = "dns" }
      timeouts   = { create = "40m", delete = "35m" }
    }
  }

  assert {
    condition     = length(azurerm_private_dns_zone.this) == 3 && contains(keys(azurerm_private_dns_zone.this), "privatelink.dp.kubernetesconfiguration.azure.com")
    error_message = "All three zones named should be made, the Kubernetes one included."
  }

  assert {
    condition     = alltrue([for zone in azurerm_private_dns_zone.this : zone.resource_group_name == "rg-ldo-uks-dns"])
    error_message = "The zones should go in the resource group parsed from private_dns_zones.resource_group_id."
  }

  assert {
    condition     = length(azurerm_private_dns_zone_virtual_network_link.this) == 6
    error_message = "Each of the three zones should be linked to both networks."
  }

  assert {
    condition = (
      azurerm_private_dns_zone_virtual_network_link.this["privatelink.his.arc.azure.com|hub"].resolution_policy == "NxDomainRedirect" &&
      azurerm_private_dns_zone_virtual_network_link.this["privatelink.his.arc.azure.com|hub"].timeouts.create == "20m" &&
      azurerm_private_dns_zone_virtual_network_link.this["privatelink.his.arc.azure.com|resolver"].timeouts.create == null
    )
    error_message = "Each link should take its own resolution policy and timeouts."
  }

  assert {
    condition = (
      azurerm_private_dns_zone_virtual_network_link.this["privatelink.his.arc.azure.com|resolver"].tags == tomap({ role = "dns-resolver" }) &&
      azurerm_private_dns_zone_virtual_network_link.this["privatelink.his.arc.azure.com|hub"].tags == tomap({ owner = "dns" })
    )
    error_message = "A link should take its own tags, or else the zones' tags."
  }

  assert {
    condition     = alltrue([for zone in azurerm_private_dns_zone.this : zone.tags == tomap({ owner = "dns" })])
    error_message = "The zones' own tags should win over tags."
  }

  assert {
    condition = alltrue([
      for zone in azurerm_private_dns_zone.this :
      zone.soa_record[0].email == "hostmaster.contoso.com" && zone.soa_record[0].ttl == 3600 && zone.soa_record[0].tags == tomap({ owner = "dns" })
    ])
    error_message = "Each zone should take the SOA record given, tagged as the zone when it has no tags of its own."
  }

  assert {
    condition     = alltrue([for zone in azurerm_private_dns_zone.this : zone.timeouts.create == "40m" && zone.timeouts.delete == "35m" && zone.timeouts.read == null])
    error_message = "The zones' timeouts should be sent, with unset keys left to the provider."
  }

  assert {
    condition     = length(azurerm_private_endpoint.this.private_dns_zone_group[0].private_dns_zone_ids) == 3
    error_message = "The zone group should hold all three zones."
  }
}

run "brought_and_made_zones_combine" {
  command = plan

  variables {
    private_dns_zone_ids = {
      "privatelink.his.arc.azure.com"            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-dns/providers/Microsoft.Network/privateDnsZones/privatelink.his.arc.azure.com"
      "privatelink.guestconfiguration.azure.com" = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-dns/providers/Microsoft.Network/privateDnsZones/privatelink.guestconfiguration.azure.com"
    }
    private_dns_zones = {
      zone_names = ["privatelink.dp.kubernetesconfiguration.azure.com"]
      virtual_network_links = {
        hub = { virtual_network_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-tst-01" }
      }
    }
  }

  assert {
    condition     = keys(azurerm_private_dns_zone.this) == ["privatelink.dp.kubernetesconfiguration.azure.com"]
    error_message = "Only the zone not brought should be made."
  }

  assert {
    condition     = length(azurerm_private_endpoint.this.private_dns_zone_group[0].private_dns_zone_ids) == 3
    error_message = "The zone group should hold the zones brought and the zone made."
  }

  assert {
    condition     = length(output.private_dns_zone_ids) == 3 && output.private_dns_zone_ids["privatelink.his.arc.azure.com"] == var.private_dns_zone_ids["privatelink.his.arc.azure.com"]
    error_message = "private_dns_zone_ids should report every zone in the group."
  }
}

run "zone_group_name_can_be_set" {
  command = plan

  variables {
    private_endpoint = {
      subnet_id                   = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-tst-01/subnets/snet-pep"
      private_dns_zone_group_name = "arc-dns-zone-group"
    }
    private_dns_zone_ids = {
      "privatelink.his.arc.azure.com"            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-dns/providers/Microsoft.Network/privateDnsZones/privatelink.his.arc.azure.com"
      "privatelink.guestconfiguration.azure.com" = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-dns/providers/Microsoft.Network/privateDnsZones/privatelink.guestconfiguration.azure.com"
    }
  }

  assert {
    condition     = azurerm_private_endpoint.this.private_dns_zone_group[0].name == "arc-dns-zone-group"
    error_message = "The zone group should take the name given."
  }
}

run "made_zones_without_links_warn" {
  command = plan

  variables {
    private_dns_zones = {}
  }

  assert {
    condition     = length(azurerm_private_dns_zone.this) == 2 && length(azurerm_private_dns_zone_virtual_network_link.this) == 0
    error_message = "Zones with no links named should still be made, unlinked."
  }

  expect_failures = [check.made_zones_are_linked]
}

run "made_zone_ids_reach_the_zone_group" {
  command = apply

  # A mocked id is random text, and a link checks its zone's id is one.
  override_resource {
    target = azurerm_private_dns_zone.this["privatelink.his.arc.azure.com"]
    values = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.Network/privateDnsZones/privatelink.his.arc.azure.com" }
  }

  override_resource {
    target = azurerm_private_dns_zone.this["privatelink.guestconfiguration.azure.com"]
    values = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.Network/privateDnsZones/privatelink.guestconfiguration.azure.com" }
  }

  override_resource {
    target = azurerm_arc_private_link_scope.this
    values = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.HybridCompute/privateLinkScopes/pls-ldo-uks-tst-01" }
  }

  variables {
    private_dns_zones = {
      virtual_network_links = {
        hub = { virtual_network_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-tst-01" }
      }
    }
  }

  assert {
    condition = azurerm_private_endpoint.this.private_dns_zone_group[0].private_dns_zone_ids == tolist([
      "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.Network/privateDnsZones/privatelink.guestconfiguration.azure.com",
      "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01/providers/Microsoft.Network/privateDnsZones/privatelink.his.arc.azure.com",
    ])
    error_message = "The zone group should hold the ids of the zones made."
  }

  assert {
    condition     = alltrue([for key, link in azurerm_private_dns_zone_virtual_network_link.this : link.private_dns_zone_id == azurerm_private_dns_zone.this[split("|", key)[0]].id])
    error_message = "Each link should be on its own zone."
  }

  assert {
    condition     = keys(output.private_dns_zone_virtual_network_link_ids) == ["privatelink.guestconfiguration.azure.com|hub", "privatelink.his.arc.azure.com|hub"]
    error_message = "private_dns_zone_virtual_network_link_ids should report each link by zone and link name."
  }
}

# A stack that makes its network and zones alongside the scope: their ids are unknown at plan, which
# must not stop the plan, since every for_each key comes from names alone.
run "ids_unknown_until_apply_still_plan" {
  command = plan

  module {
    source = "./tests/fixtures/same-apply"
  }

  assert {
    condition     = keys(output.link_ids) == ["privatelink.dp.kubernetesconfiguration.azure.com|hub"]
    error_message = "The link should be planned though its network's id is not yet known."
  }

  assert {
    condition     = length(output.zone_ids) == 3
    error_message = "The zone group should be planned with all three zones though their ids are not yet known."
  }
}
