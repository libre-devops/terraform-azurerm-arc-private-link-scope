<!--
  Header for the minimal example README. Edit this file, then run `just docs`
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

# Minimal example

The smallest call that resolves: a resource group and a network with a subnet for the endpoint, then
the Azure Arc private link scope with public network access off (the default), its private endpoint
in the subnet, and the two private DNS zones every Arc-enabled server needs, made by the module and
linked to the network. The environment comes from the Terraform workspace (`terraform.workspace`),
not a variable. Run it with `just e2e minimal`, which applies the stack then always destroys it.

Connect a machine to the scope with the `private_link_scope_id` output, in the region the scope is
in (`uksouth` by default): see [Connecting machines](../../README.md#connecting-machines).

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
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
| <a name="module_network"></a> [network](#module\_network) | libre-devops/network/azurerm | ~> 5.0 |
| <a name="module_rg"></a> [rg](#module\_rg) | libre-devops/rg/azurerm | ~> 5.0 |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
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
