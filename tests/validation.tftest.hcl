# Plan-time tests that every input the module cannot use fails the plan, naming the input, before
# anything reaches Azure. The azurerm provider is mocked.

mock_provider "azurerm" {}

variables {
  name              = "pls-ldo-uks-tst-01"
  location          = "uksouth"
  resource_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-01"
  private_endpoint = {
    subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-tst-01/subnets/snet-pep"
  }
}

run "location_must_be_a_region_name" {
  command = plan
  variables {
    location = "UK South"
  }
  expect_failures = [var.location]
}

run "name_must_use_allowed_characters" {
  command = plan
  variables {
    name = "pls arc/prd"
  }
  expect_failures = [var.name]
}

run "resource_group_id_must_be_a_resource_group" {
  command = plan
  variables {
    resource_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-tst-01"
  }
  expect_failures = [var.resource_group_id]
}

run "subnet_id_must_be_a_subnet" {
  command = plan
  variables {
    private_endpoint = {
      subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-tst-01"
    }
  }
  expect_failures = [var.private_endpoint]
}

run "endpoint_name_must_be_valid" {
  command = plan
  variables {
    private_endpoint = {
      subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-tst-01/subnets/snet-pep"
      name      = "pep-arc-"
    }
  }
  expect_failures = [var.private_endpoint]
}

run "derived_endpoint_name_must_be_valid" {
  command = plan
  variables {
    name = "pls.arc."
  }
  expect_failures = [azurerm_private_endpoint.this]
}

run "endpoint_location_must_be_a_region_name" {
  command = plan
  variables {
    private_endpoint = {
      subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-tst-01/subnets/snet-pep"
      location  = "UK West"
    }
  }
  expect_failures = [var.private_endpoint]
}

run "endpoint_resource_group_id_must_be_a_resource_group" {
  command = plan
  variables {
    private_endpoint = {
      subnet_id         = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-tst-01/subnets/snet-pep"
      resource_group_id = "rg-ldo-uks-tst-net"
    }
  }
  expect_failures = [var.private_endpoint]
}

run "network_interface_name_must_be_valid" {
  command = plan
  variables {
    private_endpoint = {
      subnet_id                     = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-tst-01/subnets/snet-pep"
      custom_network_interface_name = "nic pep"
    }
  }
  expect_failures = [var.private_endpoint]
}

run "connection_and_zone_group_names_cannot_be_empty" {
  command = plan
  variables {
    private_endpoint = {
      subnet_id                       = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-tst-01/subnets/snet-pep"
      private_service_connection_name = " "
      private_dns_zone_group_name     = ""
    }
  }
  expect_failures = [var.private_endpoint]
}

run "static_address_must_be_one_address" {
  command = plan
  variables {
    private_endpoint = {
      subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-tst-01/subnets/snet-pep"
      ip_configurations = [
        { name = "server", private_ip_address = "10.20.0.0/28", member_name = "HybridCompute.Server" },
        { name = "guest-config", private_ip_address = "10.20.0.300", member_name = "GuestConfig.DP" },
      ]
    }
  }
  expect_failures = [var.private_endpoint]
}

run "static_addresses_cannot_repeat_a_member" {
  command = plan
  variables {
    private_endpoint = {
      subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-tst-01/subnets/snet-pep"
      ip_configurations = [
        { name = "server-1", private_ip_address = "10.20.0.10", member_name = "HybridCompute.Server" },
        { name = "server-2", private_ip_address = "10.20.0.11", member_name = "HybridCompute.Server" },
      ]
    }
  }
  expect_failures = [var.private_endpoint]
}

run "ip_version_type_must_be_known" {
  command = plan
  variables {
    private_endpoint = {
      subnet_id       = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-tst-01/subnets/snet-pep"
      ip_version_type = "IPv5"
    }
  }
  expect_failures = [var.private_endpoint]
}

run "brought_zone_must_be_an_arc_zone" {
  command = plan
  variables {
    private_dns_zone_ids = {
      "privatelink.his.arc.azure.com"            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-dns/providers/Microsoft.Network/privateDnsZones/privatelink.his.arc.azure.com"
      "privatelink.guestconfiguration.azure.com" = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-dns/providers/Microsoft.Network/privateDnsZones/privatelink.guestconfiguration.azure.com"
      "privatelink.blob.core.windows.net"        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-dns/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net"
    }
  }
  expect_failures = [var.private_dns_zone_ids]
}

run "brought_zone_id_must_match_its_name" {
  command = plan
  variables {
    private_dns_zone_ids = {
      "privatelink.his.arc.azure.com"            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-dns/providers/Microsoft.Network/privateDnsZones/privatelink.guestconfiguration.azure.com"
      "privatelink.guestconfiguration.azure.com" = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-dns/providers/Microsoft.Network/privateDnsZones/privatelink.guestconfiguration.azure.com"
    }
  }
  expect_failures = [var.private_dns_zone_ids]
}

run "brought_zone_id_must_be_a_private_dns_zone" {
  command = plan
  variables {
    private_dns_zone_ids = {
      "privatelink.his.arc.azure.com"            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-dns/providers/Microsoft.Network/dnszones/privatelink.his.arc.azure.com"
      "privatelink.guestconfiguration.azure.com" = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-dns/providers/Microsoft.Network/privateDnsZones/privatelink.guestconfiguration.azure.com"
    }
  }
  expect_failures = [var.private_dns_zone_ids]
}

run "zone_group_needs_both_server_zones" {
  command = plan
  variables {
    private_dns_zone_ids = {
      "privatelink.his.arc.azure.com" = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-dns/providers/Microsoft.Network/privateDnsZones/privatelink.his.arc.azure.com"
    }
  }
  expect_failures = [var.private_dns_zone_ids]
}

run "zone_cannot_be_brought_and_made" {
  command = plan
  variables {
    private_dns_zone_ids = {
      "privatelink.his.arc.azure.com"            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-dns/providers/Microsoft.Network/privateDnsZones/privatelink.his.arc.azure.com"
      "privatelink.guestconfiguration.azure.com" = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-dns/providers/Microsoft.Network/privateDnsZones/privatelink.guestconfiguration.azure.com"
    }
    private_dns_zones = {
      virtual_network_links = {
        hub = { virtual_network_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-tst-01" }
      }
    }
  }
  expect_failures = [var.private_dns_zone_ids]
}

run "made_zones_must_be_arc_zones" {
  command = plan
  variables {
    private_dns_zones = {
      zone_names = ["privatelink.his.arc.azure.com", "privatelink.guestconfiguration.azure.com", "privatelink.vaultcore.azure.net"]
    }
  }
  expect_failures = [var.private_dns_zones]
}

run "made_zones_cannot_be_an_empty_list" {
  command = plan
  variables {
    private_dns_zones = {
      zone_names = []
    }
  }
  expect_failures = [var.private_dns_zones]
}

run "made_zones_resource_group_id_must_be_a_resource_group" {
  command = plan
  variables {
    private_dns_zones = {
      resource_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000"
    }
  }
  expect_failures = [var.private_dns_zones]
}

run "link_name_must_be_valid" {
  command = plan
  variables {
    private_dns_zones = {
      virtual_network_links = {
        "-hub" = { virtual_network_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-tst-01" }
      }
    }
  }
  expect_failures = [var.private_dns_zones]
}

run "link_network_must_be_a_virtual_network" {
  command = plan
  variables {
    private_dns_zones = {
      virtual_network_links = {
        hub = { virtual_network_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-tst-01/subnets/snet-pep" }
      }
    }
  }
  expect_failures = [var.private_dns_zones]
}

run "link_resolution_policy_must_be_known" {
  command = plan
  variables {
    private_dns_zones = {
      virtual_network_links = {
        hub = {
          virtual_network_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-ldo-uks-tst-01"
          resolution_policy  = "FallbackToInternet"
        }
      }
    }
  }
  expect_failures = [var.private_dns_zones]
}
