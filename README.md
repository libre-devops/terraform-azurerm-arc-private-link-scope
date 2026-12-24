<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform Azure Arc Private Link Scope

Azure Arc-enabled servers that reach Azure **privately**: an Azure Arc private link scope with public
network access off, a private endpoint for it in your subnet, and its private DNS zones, yours or
made here.

[![CI](https://github.com/libre-devops/terraform-azurerm-arc-private-link-scope/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-azurerm-arc-private-link-scope/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-azurerm-arc-private-link-scope?sort=semver&label=release)](https://github.com/libre-devops/terraform-azurerm-arc-private-link-scope/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-azurerm-arc-private-link-scope)](./LICENSE)

---

A server outside Azure runs the Azure Connected Machine agent, which talks to Azure Arc. With a
private link scope it does so over your ExpressRoute or VPN, to private addresses in your virtual
network, and the scope can refuse the public endpoints altogether. One scope and one private endpoint
serve every machine in the scope. Machines join it when they connect
(`azcmagent connect --private-link-scope`), which the Libre DevOps
[Ansible role](https://github.com/libre-devops/ansible-role-azure-arc) and
[Puppet module](https://github.com/libre-devops/puppet-azure-arc) do; this module makes the Azure side.

---

## What it makes

- An Azure Arc private link scope (`Microsoft.HybridCompute/privateLinkScopes`). Public network
  access is **off** unless you turn it on, so machines in the scope can use only the private
  endpoint. Microsoft's own default is on; a `check` warns when you turn it on.
- A private endpoint for the scope's `hybridcompute` subresource, in the subnet you give, with
  addresses Azure assigns or the static ones you set.
- The endpoint's DNS zone group, which writes the endpoint's records into the Arc private DNS zones:
  zones you bring by id, zones the module makes and links to your virtual networks, or both.

## Private DNS: zones you bring, or zones it makes

The zones are the ones Microsoft lists for an Azure Arc private link scope
([Microsoft Learn: Azure Private Endpoint private DNS zone values](https://learn.microsoft.com/en-us/azure/private-link/private-endpoint-dns)):

| Zone | Needed for |
| ---- | ---------- |
| `privatelink.his.arc.azure.com` | Every Arc-enabled server: the agent's metadata and hybrid identity services. |
| `privatelink.guestconfiguration.azure.com` | Every Arc-enabled server: extension management and guest configuration. |
| `privatelink.dp.kubernetesconfiguration.azure.com` | Only Arc-enabled Kubernetes extensions. |

The zone group must hold the first two, and the plan fails if it holds one without the other.

**Bring them** when a central DNS stack already holds them, as it does for every other private
endpoint. [terraform-azurerm-private-dns-zone](https://github.com/libre-devops/terraform-azurerm-private-dns-zone)
makes and links them (its `create_default_privatelink_zones` set includes the first two; name the
Kubernetes one in its `private_dns_zones`), and its `private_dns_zone_ids` output is the map of name
to id this module takes:

```hcl
private_dns_zone_ids = {
  for zone in ["privatelink.his.arc.azure.com", "privatelink.guestconfiguration.azure.com"] :
  zone => module.private_dns_zone.private_dns_zone_ids[zone]
}
```

**Have the module make them** for a stack with no central zones. It makes the two server zones by
default, links each to every network you name, and never turns on auto-registration:

```hcl
private_dns_zones = {
  virtual_network_links = {
    hub = { virtual_network_id = module.network.vnet_id }
  }
}
```

Both work together: bring the server zones and have the module make only
`privatelink.dp.kubernetesconfiguration.azure.com`, as the complete example does. A zone cannot be in
both.

**Give neither** when your DNS gets the records another way, for example an on-premises DNS server
with A records, or a hosts file on a few machines. The endpoint then has no zone group, and the
`private_endpoint_custom_dns_configs` output lists the names and addresses to publish.

## What it covers, and what it does not

The scope covers the Azure Arc services themselves: metadata and hybrid identity, extension
management and guest configuration, and Kubernetes configuration. Microsoft's
[Arc private link page](https://learn.microsoft.com/en-us/azure/azure-arc/servers/private-link-security)
lists what it does not cover, which this module leaves alone:

- **Microsoft Entra ID and Azure Resource Manager** stay on their public endpoints. Machines must
  reach `login.microsoftonline.com`, `login.windows.net`, `pas.windows.net` and
  `management.azure.com` (service tags `AzureActiveDirectory` and `AzureResourceManager`) to connect
  and run. Resource Manager can have a private link of its own (a resource management private link),
  which is not this module.
- **The services extensions use** each need their own private endpoint and zones: Log Analytics and
  Azure Monitor (an Azure Monitor private link scope), Azure Automation, Key Vault, and Blob Storage
  (the Custom Script Extension downloads from it).
- **The agent's packages** come from `packages.microsoft.com` or `download.microsoft.com`, or your
  mirror, not through the scope.
- **Remote access** by Windows Admin Center or SSH does not work over a private link.
- **Azure Government and 21Vianet**: Microsoft lists the Arc zones for the Azure public cloud only,
  and the module accepts only those names.

## Before you use it

- **Not yet applied to Azure.** The plan-time tests prove what the module sends; they cannot prove
  what Azure accepts. Run the minimal example in a test subscription before you rely on it.
- **One scope per virtual network.** Microsoft allows at most one Arc private link scope to be
  associated with a virtual network, and a machine belongs to one scope.
- **Regions.** The scope and its machines must be in the same region (`location`, and the agent's
  `--location`). The endpoint must be in its virtual network's region, which may differ:
  `private_endpoint.location`.
- **Every machine must resolve the same endpoint**, through the same DNS forwarder. On-premises DNS
  forwards the Arc names to Azure DNS (a DNS Private Resolver or a forwarder in a linked network), or
  holds the records itself.
- **A network and a zone serve private link machines only.** Arc resources not in a private link
  scope must resolve the public endpoints, so they cannot share a network or zone with these.
- **Public network access off** stops machines in the scope reaching Arc over the internet. Machines
  not in the scope are unaffected. Turn it on only for a move from public to private.
- **Machines already connected** are added to the scope in Azure
  (`az connectedmachine update --private-link-scope-resource-id`), which Microsoft says can take 15
  minutes. The agent must be version 1.4 or later.
- **Azure Policy and zone groups.** If a policy deploys DNS zone groups on private endpoints, as Azure
  landing zones do, it and this module both manage this endpoint's. Give the zones here and exempt
  the endpoint from the policy: with no zones given, each plan removes the zone group the policy
  added.
- **Resource providers.** The subscription needs `Microsoft.HybridCompute` and `Microsoft.Network`
  registered; azurerm 5 registers none by itself (the examples' provider block names both).

## Usage

```hcl
module "arc_private_link_scope" {
  source = "libre-devops/arc-private-link-scope/azurerm"

  name              = "pls-arc-prd-uks"
  location          = "uksouth"
  resource_group_id = module.rg.ids["rg-arc-prd-uks"]

  private_endpoint = {
    subnet_id = module.network.subnet_ids["snet-pep"]
  }

  private_dns_zones = {
    virtual_network_links = {
      hub = { virtual_network_id = module.network.vnet_id }
    }
  }
}
```

## Connecting machines

The agent joins the scope when it connects, given the scope's id and the scope's region:

```sh
azcmagent connect --private-link-scope "$(terraform output -raw private_link_scope_id)" \
  --location "$(terraform output -raw private_link_scope_location)" ...
```

The Libre DevOps Ansible role and Puppet module take both:

| This module's output | [Ansible role](https://github.com/libre-devops/ansible-role-azure-arc) `libre_devops.azure_arc` | [Puppet module](https://github.com/libre-devops/puppet-azure-arc) `libredevops-azure_arc` |
| -------------------- | ------------------------------- | ------------------------------- |
| `private_link_scope_id` | `azure_arc_private_link_scope_id` | `azure_arc::private_link_scope_id` |
| `private_link_scope_location` | `azure_arc_location` | `azure_arc::location` |

The stack can write them where each tool reads them, here with the `hashicorp/local` provider:

```hcl
resource "local_file" "ansible_arc_private_link" {
  filename = "${path.root}/../ansible/group_vars/arc_servers/private_link.yml"
  content = yamlencode({
    azure_arc_private_link_scope_id = module.arc_private_link_scope.private_link_scope_id
    azure_arc_location              = module.arc_private_link_scope.private_link_scope_location
  })
}

resource "local_file" "hiera_arc_private_link" {
  filename = "${path.root}/../puppet/data/arc_private_link.yaml"
  content = yamlencode({
    "azure_arc::private_link_scope_id" = module.arc_private_link_scope.private_link_scope_id
    "azure_arc::location"              = module.arc_private_link_scope.private_link_scope_location
  })
}
```

or pass them on the command line, for example
`ansible-playbook arc.yml -e "azure_arc_private_link_scope_id=$(terraform output -raw private_link_scope_id)"`.

Entra ID and Resource Manager are still reached over the internet. Where the machines use a proxy for
them, bypass it for the Arc services, so their traffic goes to the private endpoint instead:
`azure_arc_proxy_bypass: [Arc]` in Ansible, `azure_arc::proxy_bypass: [Arc]` in Puppet
(`azcmagent config set proxy.bypass Arc`, agent 1.15 or later).

## Examples

- [`examples/minimal`](./examples/minimal) - the smallest call that resolves: the scope, its endpoint,
  and the two server zones made here and linked to the network.
- [`examples/complete`](./examples/complete) - the server zones brought from
  terraform-azurerm-private-dns-zone, the Kubernetes zone made here with two links, and every other
  input but static addresses and an edge zone.

## Terraform policy

[`policies`](./policies) holds [Terraform policies](https://developer.hashicorp.com/terraform/policy) for
the resources this module manages. In an HCP Terraform or Terraform Enterprise policy set they check
every plan, whichever module or resource block a resource comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `public_network_access_off` | `azurerm_arc_private_link_scope` | Set `public_network_access_enabled` to false, so that machines in the scope reach Azure Arc only through its private endpoint. Ignore this while machines are moving from public to private access. |

They warn and never stop a run, and the module works the same without them. To use them, copy the
folder at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-azure` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just schema-coverage` (every provider argument and block exposed; needs uv), `just plan`,
`just apply`, `just destroy`, `just e2e`, `just test`, `just policy` (the Terraform policies and
their tests; needs tfpolicy), and `just docs`. `just e2e` applies an example then always destroys it,
defaulting to `minimal`, so nothing is left behind. Releasing is also `just`:
`just increment-release [patch|minor|major]` bumps, tags, and publishes a GitHub release, and the
Terraform Registry picks up the tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in the table
below so the reason is auditable.

| Trivy ID | Resource | Finding | Justification |
|----------|----------|---------|---------------|
| _None_   |          |         |               |

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here. Both the file and this table are reviewed
in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_azurerm"></a> [azurerm](#requirement\_azurerm) | >= 5.14.0, < 6.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_azurerm"></a> [azurerm](#provider\_azurerm) | >= 5.14.0, < 6.0.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [azurerm_arc_private_link_scope.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/arc_private_link_scope) | resource |
| [azurerm_private_dns_zone.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/private_dns_zone) | resource |
| [azurerm_private_dns_zone_virtual_network_link.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/private_dns_zone_virtual_network_link) | resource |
| [azurerm_private_endpoint.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/private_endpoint) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_location"></a> [location](#input\_location) | Azure region of the private link scope, as a region name such as uksouth. Microsoft requires the Arc-enabled servers that use the scope to be in the same region, so it is also the --location the agent connects with. The private endpoint goes in its virtual network's region, which may differ: see private\_endpoint.location. | `string` | n/a | yes |
| <a name="input_name"></a> [name](#input\_name) | Name of the Azure Arc private link scope: letters, numbers, hyphens, underscores and periods, as the Microsoft.HybridCompute API allows. | `string` | n/a | yes |
| <a name="input_private_dns_zone_ids"></a> [private\_dns\_zone\_ids](#input\_private\_dns\_zone\_ids) | Private DNS zones you bring, for the private endpoint's DNS zone group: a map of zone name to zone<br/>id, for example from the terraform-azurerm-private-dns-zone module. The names must be the Azure Arc<br/>zones: privatelink.his.arc.azure.com, privatelink.guestconfiguration.azure.com and, for Arc-enabled<br/>Kubernetes extensions, privatelink.dp.kubernetesconfiguration.azure.com. The zones must already be<br/>linked to the virtual networks that resolve them. Combine with private\_dns\_zones to bring some zones<br/>and have the module make the rest; a zone cannot be in both. | `map(string)` | `{}` | no |
| <a name="input_private_dns_zones"></a> [private\_dns\_zones](#input\_private\_dns\_zones) | Private DNS zones the module makes and links to your virtual networks, for a stack with no central<br/>DNS zones. Null (the default) makes none.<br/><br/>- zone\_names: the zones to make. Defaults to the two every Arc-enabled server needs,<br/>  privatelink.his.arc.azure.com and privatelink.guestconfiguration.azure.com; add<br/>  privatelink.dp.kubernetesconfiguration.azure.com for Arc-enabled Kubernetes extensions.<br/>- resource\_group\_id: where the zones go. Defaults to the scope's resource group.<br/>- virtual\_network\_links: the virtual networks that resolve through the zones, keyed by link name;<br/>  each zone is linked to every one. Link the network your DNS resolver or forwarder is in. A zone<br/>  with no link resolves nothing. Auto-registration is always off: a private link zone holds only the<br/>  endpoint's records. resolution\_policy NxDomainRedirect falls back to public DNS for names the zone<br/>  does not hold.<br/>- soa\_record: the zones' SOA record, if not Azure's default.<br/>- tags: the zones' and links' tags. Defaults to tags.<br/>- timeouts: the zones' create, read, update and delete timeouts (for example "30m"). Each link takes<br/>  its own. A key left unset uses the provider's default. | <pre>object({<br/>    zone_names        = optional(set(string), ["privatelink.guestconfiguration.azure.com", "privatelink.his.arc.azure.com"])<br/>    resource_group_id = optional(string)<br/>    virtual_network_links = optional(map(object({<br/>      virtual_network_id = string<br/>      resolution_policy  = optional(string)<br/>      tags               = optional(map(string))<br/>      timeouts = optional(object({<br/>        create = optional(string)<br/>        read   = optional(string)<br/>        update = optional(string)<br/>        delete = optional(string)<br/>      }), {})<br/>    })), {})<br/>    soa_record = optional(object({<br/>      email        = string<br/>      expire_time  = optional(number)<br/>      minimum_ttl  = optional(number)<br/>      refresh_time = optional(number)<br/>      retry_time   = optional(number)<br/>      ttl          = optional(number)<br/>      tags         = optional(map(string))<br/>    }))<br/>    tags = optional(map(string))<br/>    timeouts = optional(object({<br/>      create = optional(string)<br/>      read   = optional(string)<br/>      update = optional(string)<br/>      delete = optional(string)<br/>    }), {})<br/>  })</pre> | `null` | no |
| <a name="input_private_endpoint"></a> [private\_endpoint](#input\_private\_endpoint) | The private endpoint that connects the scope to your network (subresource hybridcompute). Only<br/>subnet\_id is required.<br/><br/>- subnet\_id: the subnet the endpoint takes its addresses from. Microsoft allows one Arc private<br/>  link scope per virtual network.<br/>- name: defaults to pep-<name>. 2 to 64 characters.<br/>- location: defaults to location. Set it to the virtual network's region when that differs from the<br/>  scope's: Microsoft requires the endpoint and its network to share a region.<br/>- resource\_group\_id: defaults to the scope's resource group, for example to keep endpoints with the<br/>  network instead.<br/>- private\_service\_connection\_name: defaults to the endpoint's name.<br/>- custom\_network\_interface\_name: the endpoint's network interface. Null lets Azure name it.<br/>- private\_dns\_zone\_group\_name: the zone group's name when there are zones. Defaults to default, as<br/>  the portal names it.<br/>- ip\_configurations: static addresses, one per member of the scope's private link resource, which<br/>  `az network private-link-resource list --id <scope id>` lists as requiredMembers. Empty (the<br/>  default) lets Azure assign them from the subnet.<br/>- ip\_version\_type: IPv4 (Azure's default), IPv6 or DualStack. The last two need the network set up<br/>  for them; see the azurerm provider's documentation.<br/>- edge\_zone: the Azure Edge Zone to deploy to, if any.<br/>- tags: defaults to tags.<br/>- timeouts: create, read, update and delete (for example "30m"). A key left unset uses the<br/>  provider's default. | <pre>object({<br/>    subnet_id                       = string<br/>    name                            = optional(string)<br/>    location                        = optional(string)<br/>    resource_group_id               = optional(string)<br/>    private_service_connection_name = optional(string)<br/>    custom_network_interface_name   = optional(string)<br/>    private_dns_zone_group_name     = optional(string, "default")<br/>    ip_configurations = optional(list(object({<br/>      name               = string<br/>      private_ip_address = string<br/>      member_name        = string<br/>    })), [])<br/>    ip_version_type = optional(string)<br/>    edge_zone       = optional(string)<br/>    tags            = optional(map(string))<br/>    timeouts = optional(object({<br/>      create = optional(string)<br/>      read   = optional(string)<br/>      update = optional(string)<br/>      delete = optional(string)<br/>    }), {})<br/>  })</pre> | n/a | yes |
| <a name="input_public_network_access_enabled"></a> [public\_network\_access\_enabled](#input\_public\_network\_access\_enabled) | Whether machines in the scope may also reach Azure Arc's public endpoints. Off by default, so they connect only through the private endpoint; Microsoft's own default is on. Turn it on only for a move from public to private, then off again. | `bool` | `false` | no |
| <a name="input_resource_group_id"></a> [resource\_group\_id](#input\_resource\_group\_id) | Resource id of the resource group to create the scope in, and by default the private endpoint and any zones the module makes. The name is parsed from it (pass the rg module's ids output). | `string` | n/a | yes |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags for the scope, and by default for the private endpoint and any zones and links the module makes. | `map(string)` | `{}` | no |
| <a name="input_timeouts"></a> [timeouts](#input\_timeouts) | The scope's create, read, update and delete timeouts (for example "30m"). Each key left unset uses the provider's default. The endpoint, zones and links take their own. | <pre>object({<br/>    create = optional(string)<br/>    read   = optional(string)<br/>    update = optional(string)<br/>    delete = optional(string)<br/>  })</pre> | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_private_dns_zone_ids"></a> [private\_dns\_zone\_ids](#output\_private\_dns\_zone\_ids) | Every zone in the private endpoint's DNS zone group, brought or made, as a map of zone name to id. Empty when there is no zone group. |
| <a name="output_private_dns_zone_virtual_network_link_ids"></a> [private\_dns\_zone\_virtual\_network\_link\_ids](#output\_private\_dns\_zone\_virtual\_network\_link\_ids) | The virtual network links of the zones the module makes, as a map of "<zone>\|<link name>" to link id. |
| <a name="output_private_endpoint_custom_dns_configs"></a> [private\_endpoint\_custom\_dns\_configs](#output\_private\_endpoint\_custom\_dns\_configs) | The names the private endpoint answers for and their addresses, as a map of FQDN to IP addresses: the records an on-premises DNS server or a hosts file needs when Azure private DNS zones are not used. Azure may leave it empty while a DNS zone group holds the records. |
| <a name="output_private_endpoint_id"></a> [private\_endpoint\_id](#output\_private\_endpoint\_id) | The id of the private endpoint. |
| <a name="output_private_endpoint_ip_addresses"></a> [private\_endpoint\_ip\_addresses](#output\_private\_endpoint\_ip\_addresses) | Every private IP address of the private endpoint, sorted, as its connection, its custom DNS configs and its DNS zone group's records report them. Empty until the endpoint exists. |
| <a name="output_private_link_scope_id"></a> [private\_link\_scope\_id](#output\_private\_link\_scope\_id) | The id of the Azure Arc private link scope: what azcmagent connect --private-link-scope takes, and the libre\_devops.azure\_arc Ansible role's azure\_arc\_private\_link\_scope\_id or the azure\_arc Puppet class's private\_link\_scope\_id. |
| <a name="output_private_link_scope_location"></a> [private\_link\_scope\_location](#output\_private\_link\_scope\_location) | The scope's region. Machines that use the scope must connect to the same region (azcmagent connect --location). |
| <a name="output_private_link_scope_name"></a> [private\_link\_scope\_name](#output\_private\_link\_scope\_name) | The name of the Azure Arc private link scope. |
<!-- END_TF_DOCS -->
