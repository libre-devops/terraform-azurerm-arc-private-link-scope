# Test fixture: the module called with a virtual network and DNS zones whose ids are not known until
# apply, as when the stack makes them alongside the scope. terraform_data's id is one such value.
terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 5.14.0, < 6.0.0"
    }
  }
}

resource "terraform_data" "made_later" {
  input = "network"
}

locals {
  subscription = "/subscriptions/00000000-0000-0000-0000-000000000000"
}

module "arc_private_link_scope" {
  source = "../../.."

  name              = "pls-ldo-uks-tst-01"
  location          = "uksouth"
  resource_group_id = "${local.subscription}/resourceGroups/rg-ldo-uks-tst-01"

  private_endpoint = {
    subnet_id = "${local.subscription}/resourceGroups/rg-ldo-uks-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-${terraform_data.made_later.id}/subnets/snet-pep"
  }

  private_dns_zone_ids = {
    "privatelink.his.arc.azure.com"            = "${local.subscription}/resourceGroups/rg-${terraform_data.made_later.id}/providers/Microsoft.Network/privateDnsZones/privatelink.his.arc.azure.com"
    "privatelink.guestconfiguration.azure.com" = "${local.subscription}/resourceGroups/rg-${terraform_data.made_later.id}/providers/Microsoft.Network/privateDnsZones/privatelink.guestconfiguration.azure.com"
  }

  private_dns_zones = {
    zone_names = ["privatelink.dp.kubernetesconfiguration.azure.com"]
    virtual_network_links = {
      hub = { virtual_network_id = "${local.subscription}/resourceGroups/rg-ldo-uks-tst-net/providers/Microsoft.Network/virtualNetworks/vnet-${terraform_data.made_later.id}" }
    }
  }
}

output "link_ids" {
  value = module.arc_private_link_scope.private_dns_zone_virtual_network_link_ids
}

output "zone_ids" {
  value = module.arc_private_link_scope.private_dns_zone_ids
}
