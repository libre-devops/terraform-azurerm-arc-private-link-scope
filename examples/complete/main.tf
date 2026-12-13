locals {
  location      = lookup(var.regions, var.loc, "uksouth")
  rg_name       = "rg-${var.short}-${var.loc}-${terraform.workspace}-arc-002"
  dns_rg_name   = "rg-${var.short}-${var.loc}-${terraform.workspace}-dns-002"
  hub_vnet_name = "vnet-${var.short}-${var.loc}-${terraform.workspace}-hub-002"
  dns_vnet_name = "vnet-${var.short}-${var.loc}-${terraform.workspace}-dns-002"
  scope_name    = "pls-${var.short}-${var.loc}-${terraform.workspace}-002"
}

module "tags" {
  source  = "libre-devops/tags/azurerm"
  version = "~> 4.0"

  environment     = "prd"
  cost_centre     = "1888/67"
  owner           = "platform@example.com"
  deployed_branch = var.deployed_branch
  deployed_repo   = var.deployed_repo
  additional_tags = { Application = "terraform-azurerm-arc-private-link-scope" }
}

module "rg" {
  source  = "libre-devops/rg/azurerm"
  version = "~> 5.0"

  resource_groups = [
    { name = local.rg_name, location = local.location, tags = module.tags.tags },
    { name = local.dns_rg_name, location = local.location, tags = module.tags.tags },
  ]
}

# The network the private endpoint goes in.
module "network_hub" {
  source  = "libre-devops/network/azurerm"
  version = "~> 5.0"

  resource_group_id = module.rg.ids[local.rg_name]
  location          = local.location
  tags              = module.tags.tags

  vnet_name     = local.hub_vnet_name
  address_space = ["10.41.0.0/24"]
  subnets = {
    "snet-pep" = { address_prefixes = ["10.41.0.0/27"] }
  }
}

# A second network, standing in for the one a DNS resolver or forwarder sits in: on-premises DNS
# forwards the Arc names there, so the zones must answer in it too.
module "network_dns" {
  source  = "libre-devops/network/azurerm"
  version = "~> 5.0"

  resource_group_id = module.rg.ids[local.dns_rg_name]
  location          = local.location
  tags              = module.tags.tags

  vnet_name     = local.dns_vnet_name
  address_space = ["10.42.0.0/24"]
  subnets       = {}
}

# The two zones every Arc-enabled server needs, made by the private-dns-zone module, as a central DNS
# stack would hold them for every private endpoint, and linked to both networks.
module "private_dns_zone" {
  source  = "libre-devops/private-dns-zone/azurerm"
  version = "~> 5.0"

  resource_group_id = module.rg.ids[local.dns_rg_name]
  tags              = module.tags.tags

  private_dns_zones = {
    "privatelink.his.arc.azure.com"            = {}
    "privatelink.guestconfiguration.azure.com" = {}
  }
  default_vnet_links = {
    hub = { virtual_network_id = module.network_hub.vnet_id }
    dns = { virtual_network_id = module.network_dns.vnet_id }
  }
}

# Complete call: every input but static addresses and an edge zone (see the README). The server zones
# are brought from the central module; the Kubernetes configuration zone, which it does not make, is
# made here, with its own links.
module "arc_private_link_scope" {
  source = "../../"

  name                          = local.scope_name
  location                      = local.location
  resource_group_id             = module.rg.ids[local.rg_name]
  public_network_access_enabled = false
  tags                          = module.tags.tags
  timeouts                      = { create = "30m", delete = "30m" }

  private_endpoint = {
    subnet_id                       = module.network_hub.subnet_ids["snet-pep"]
    name                            = "pep-${local.scope_name}"
    location                        = local.location
    resource_group_id               = module.rg.ids[local.rg_name]
    private_service_connection_name = "psc-${local.scope_name}"
    custom_network_interface_name   = "nic-pep-${local.scope_name}"
    private_dns_zone_group_name     = "arc"
    ip_version_type                 = "IPv4"
    tags                            = merge(module.tags.tags, { Role = "arc-private-endpoint" })
    timeouts                        = { create = "45m", delete = "45m" }
  }

  private_dns_zone_ids = {
    for zone in ["privatelink.his.arc.azure.com", "privatelink.guestconfiguration.azure.com"] :
    zone => module.private_dns_zone.private_dns_zone_ids[zone]
  }

  private_dns_zones = {
    zone_names        = ["privatelink.dp.kubernetesconfiguration.azure.com"]
    resource_group_id = module.rg.ids[local.dns_rg_name]
    virtual_network_links = {
      hub = { virtual_network_id = module.network_hub.vnet_id, resolution_policy = "NxDomainRedirect" }
      dns = { virtual_network_id = module.network_dns.vnet_id, timeouts = { create = "30m" } }
    }
    soa_record = { email = "azureprivatedns-host.microsoft.com", ttl = 3600 }
    tags       = merge(module.tags.tags, { Role = "arc-private-dns" })
    timeouts   = { create = "30m" }
  }
}
