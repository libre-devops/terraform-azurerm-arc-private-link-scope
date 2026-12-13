locals {
  location  = lookup(var.regions, var.loc, "uksouth")
  rg_name   = "rg-${var.short}-${var.loc}-${terraform.workspace}-arc-001"
  vnet_name = "vnet-${var.short}-${var.loc}-${terraform.workspace}-arc-001"
}

module "rg" {
  source  = "libre-devops/rg/azurerm"
  version = "~> 5.0"

  resource_groups = [{ name = local.rg_name, location = local.location }]
}

module "network" {
  source  = "libre-devops/network/azurerm"
  version = "~> 5.0"

  resource_group_id = module.rg.ids[local.rg_name]
  location          = local.location

  vnet_name     = local.vnet_name
  address_space = ["10.40.0.0/24"]
  subnets = {
    "snet-pep" = { address_prefixes = ["10.40.0.0/27"] }
  }
}

# The smallest call that resolves: the scope with public access off (the default), its endpoint in
# the subnet, and the two Arc zones every server needs, made here and linked to the network. The
# environment comes from the Terraform workspace (terraform.workspace), not a variable.
module "arc_private_link_scope" {
  source = "../../"

  name              = "pls-${var.short}-${var.loc}-${terraform.workspace}-001"
  location          = local.location
  resource_group_id = module.rg.ids[local.rg_name]

  private_endpoint = {
    subnet_id = module.network.subnet_ids["snet-pep"]
  }

  private_dns_zones = {
    virtual_network_links = {
      (local.vnet_name) = { virtual_network_id = module.network.vnet_id }
    }
  }
}
