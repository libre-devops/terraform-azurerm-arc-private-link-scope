<!--
  Header for the complete example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Complete example

The module as a hub-and-spoke estate would use it. Two networks: the hub, where the private endpoint
goes, and a second standing in for the network a DNS resolver sits in. The two server zones,
`privatelink.his.arc.azure.com` and `privatelink.guestconfiguration.azure.com`, are made centrally by
[terraform-azurerm-private-dns-zone](https://github.com/libre-devops/terraform-azurerm-private-dns-zone)
and brought by id; the module makes only `privatelink.dp.kubernetesconfiguration.azure.com`, linked
to both networks, one link falling back to public DNS. Every other input is set: names for the
endpoint, its connection, network interface and zone group, a separate resource group for the zones,
tags, an SOA record and timeouts.

Two inputs are left out. Static addresses (`private_endpoint.ip_configurations`) need one address per
member of the scope's private link resource, which `az network private-link-resource list --id <scope
id>` lists once the scope exists; the tests cover them. An edge zone does not exist in the example's
regions.

The environment comes from the Terraform workspace (`terraform.workspace`), not a variable. Run it
with `just e2e complete`, which applies the stack then always destroys it.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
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
```

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_azurerm"></a> [azurerm](#requirement\_azurerm) | >= 5.14.0, < 6.0.0 |

## Providers

No providers.

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_arc_private_link_scope"></a> [arc\_private\_link\_scope](#module\_arc\_private\_link\_scope) | ../../ | n/a |
| <a name="module_network_dns"></a> [network\_dns](#module\_network\_dns) | libre-devops/network/azurerm | ~> 5.0 |
| <a name="module_network_hub"></a> [network\_hub](#module\_network\_hub) | libre-devops/network/azurerm | ~> 5.0 |
| <a name="module_private_dns_zone"></a> [private\_dns\_zone](#module\_private\_dns\_zone) | libre-devops/private-dns-zone/azurerm | ~> 5.0 |
| <a name="module_rg"></a> [rg](#module\_rg) | libre-devops/rg/azurerm | ~> 5.0 |
| <a name="module_tags"></a> [tags](#module\_tags) | libre-devops/tags/azurerm | ~> 4.0 |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_deployed_branch"></a> [deployed\_branch](#input\_deployed\_branch) | Git branch the deployment came from. Auto-filled in CI from TF\_VAR\_deployed\_branch. | `string` | `""` | no |
| <a name="input_deployed_repo"></a> [deployed\_repo](#input\_deployed\_repo) | Repository URL the deployment came from. Auto-filled in CI from TF\_VAR\_deployed\_repo. | `string` | `""` | no |
| <a name="input_loc"></a> [loc](#input\_loc) | Outfix: short Azure region code used in resource names (for example uks). | `string` | `"uks"` | no |
| <a name="input_regions"></a> [regions](#input\_regions) | Map of short region codes to Azure region slugs. | `map(string)` | <pre>{<br/>  "eus": "eastus",<br/>  "euw": "westeurope",<br/>  "uks": "uksouth",<br/>  "ukw": "ukwest"<br/>}</pre> | no |
| <a name="input_short"></a> [short](#input\_short) | Infix: short product code used in resource names. | `string` | `"ldo"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_private_dns_zone_ids"></a> [private\_dns\_zone\_ids](#output\_private\_dns\_zone\_ids) | The zones in the endpoint's DNS zone group, by name. |
| <a name="output_private_endpoint_id"></a> [private\_endpoint\_id](#output\_private\_endpoint\_id) | The id of the private endpoint. |
| <a name="output_private_endpoint_ip_addresses"></a> [private\_endpoint\_ip\_addresses](#output\_private\_endpoint\_ip\_addresses) | The private endpoint's IP addresses. |
| <a name="output_private_link_scope_id"></a> [private\_link\_scope\_id](#output\_private\_link\_scope\_id) | The scope's id, for azcmagent connect --private-link-scope. |
| <a name="output_private_link_scope_name"></a> [private\_link\_scope\_name](#output\_private\_link\_scope\_name) | The scope's name. |
<!-- END_TF_DOCS -->
