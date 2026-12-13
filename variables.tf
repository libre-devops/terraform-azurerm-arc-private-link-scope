variable "location" {
  description = "Azure region of the private link scope, as a region name such as uksouth. Microsoft requires the Arc-enabled servers that use the scope to be in the same region, so it is also the --location the agent connects with. The private endpoint goes in its virtual network's region, which may differ: see private_endpoint.location."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*$", var.location))
    error_message = "location must be an Azure region name in lower case with no spaces, for example uksouth (not \"UK South\"): the Arc agent's --location takes the same form."
  }
}

variable "name" {
  description = "Name of the Azure Arc private link scope: letters, numbers, hyphens, underscores and periods, as the Microsoft.HybridCompute API allows."
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z0-9_.-]+$", var.name))
    error_message = "name must be letters, numbers, hyphens, underscores and periods only, and not empty."
  }
}

variable "private_dns_zone_ids" {
  description = <<DESC
Private DNS zones you bring, for the private endpoint's DNS zone group: a map of zone name to zone
id, for example from the terraform-azurerm-private-dns-zone module. The names must be the Azure Arc
zones: privatelink.his.arc.azure.com, privatelink.guestconfiguration.azure.com and, for Arc-enabled
Kubernetes extensions, privatelink.dp.kubernetesconfiguration.azure.com. The zones must already be
linked to the virtual networks that resolve them. Combine with private_dns_zones to bring some zones
and have the module make the rest; a zone cannot be in both.
DESC
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition = alltrue([
      for zone in keys(var.private_dns_zone_ids) : contains([
        "privatelink.dp.kubernetesconfiguration.azure.com",
        "privatelink.guestconfiguration.azure.com",
        "privatelink.his.arc.azure.com",
      ], zone)
    ])
    error_message = "Each private_dns_zone_ids key must be an Azure Arc zone name: privatelink.his.arc.azure.com, privatelink.guestconfiguration.azure.com or privatelink.dp.kubernetesconfiguration.azure.com."
  }

  validation {
    condition = alltrue([
      for zone, id in var.private_dns_zone_ids :
      lower(try(provider::azurerm::parse_resource_id(id).full_resource_type, "")) == "microsoft.network/privatednszones" &&
      lower(try(provider::azurerm::parse_resource_id(id).resource_name, "")) == zone
    ])
    error_message = "Each private_dns_zone_ids value must be the id of the private DNS zone its key names (/subscriptions/<id>/resourceGroups/<name>/providers/Microsoft.Network/privateDnsZones/<the key>)."
  }

  validation {
    condition = length(setintersection(
      keys(var.private_dns_zone_ids),
      var.private_dns_zones == null ? [] : var.private_dns_zones.zone_names,
    )) == 0
    error_message = "A zone is both in private_dns_zone_ids and in private_dns_zones.zone_names: bring it or have the module make it, not both."
  }

  validation {
    condition = (
      length(var.private_dns_zone_ids) + (var.private_dns_zones == null ? 0 : length(var.private_dns_zones.zone_names)) == 0 ||
      length(setsubtract(
        ["privatelink.his.arc.azure.com", "privatelink.guestconfiguration.azure.com"],
        setunion(keys(var.private_dns_zone_ids), var.private_dns_zones == null ? [] : var.private_dns_zones.zone_names),
      )) == 0
    )
    error_message = "The DNS zone group needs both privatelink.his.arc.azure.com and privatelink.guestconfiguration.azure.com, brought in private_dns_zone_ids or made through private_dns_zones: the agent uses both services."
  }
}

variable "private_dns_zones" {
  description = <<DESC
Private DNS zones the module makes and links to your virtual networks, for a stack with no central
DNS zones. Null (the default) makes none.

- zone_names: the zones to make. Defaults to the two every Arc-enabled server needs,
  privatelink.his.arc.azure.com and privatelink.guestconfiguration.azure.com; add
  privatelink.dp.kubernetesconfiguration.azure.com for Arc-enabled Kubernetes extensions.
- resource_group_id: where the zones go. Defaults to the scope's resource group.
- virtual_network_links: the virtual networks that resolve through the zones, keyed by link name;
  each zone is linked to every one. Link the network your DNS resolver or forwarder is in. A zone
  with no link resolves nothing. Auto-registration is always off: a private link zone holds only the
  endpoint's records. resolution_policy NxDomainRedirect falls back to public DNS for names the zone
  does not hold.
- soa_record: the zones' SOA record, if not Azure's default.
- tags: the zones' and links' tags. Defaults to tags.
- timeouts: the zones' create, read, update and delete timeouts (for example "30m"). Each link takes
  its own. A key left unset uses the provider's default.
DESC
  type = object({
    zone_names        = optional(set(string), ["privatelink.guestconfiguration.azure.com", "privatelink.his.arc.azure.com"])
    resource_group_id = optional(string)
    virtual_network_links = optional(map(object({
      virtual_network_id = string
      resolution_policy  = optional(string)
      tags               = optional(map(string))
      timeouts = optional(object({
        create = optional(string)
        read   = optional(string)
        update = optional(string)
        delete = optional(string)
      }), {})
    })), {})
    soa_record = optional(object({
      email        = string
      expire_time  = optional(number)
      minimum_ttl  = optional(number)
      refresh_time = optional(number)
      retry_time   = optional(number)
      ttl          = optional(number)
      tags         = optional(map(string))
    }))
    tags = optional(map(string))
    timeouts = optional(object({
      create = optional(string)
      read   = optional(string)
      update = optional(string)
      delete = optional(string)
    }), {})
  })
  default = null

  validation {
    condition = var.private_dns_zones == null || alltrue([
      for zone in try(var.private_dns_zones.zone_names, []) : contains([
        "privatelink.dp.kubernetesconfiguration.azure.com",
        "privatelink.guestconfiguration.azure.com",
        "privatelink.his.arc.azure.com",
      ], zone)
    ])
    error_message = "private_dns_zones.zone_names takes only the Azure Arc zones: privatelink.his.arc.azure.com, privatelink.guestconfiguration.azure.com and privatelink.dp.kubernetesconfiguration.azure.com."
  }

  validation {
    condition     = var.private_dns_zones == null || length(try(var.private_dns_zones.zone_names, [])) > 0
    error_message = "private_dns_zones.zone_names is empty: leave private_dns_zones null to make no zones."
  }

  validation {
    condition     = try(var.private_dns_zones.resource_group_id, null) == null || try(provider::azurerm::parse_resource_id(var.private_dns_zones.resource_group_id).resource_type, "") == "resourceGroups"
    error_message = "private_dns_zones.resource_group_id must be a resource group id of the form /subscriptions/<sub>/resourceGroups/<name>."
  }

  validation {
    condition = alltrue([
      for name, link in try(var.private_dns_zones.virtual_network_links, {}) :
      can(regex("^[a-zA-Z0-9]([a-zA-Z0-9_.-]{0,78}[a-zA-Z0-9_])?$", name))
    ])
    error_message = "Each private_dns_zones.virtual_network_links key is a link name: 1 to 80 letters, numbers, underscores, periods and hyphens, starting with a letter or number and ending with a letter, number or underscore."
  }

  validation {
    condition = alltrue([
      for name, link in try(var.private_dns_zones.virtual_network_links, {}) :
      lower(try(provider::azurerm::parse_resource_id(link.virtual_network_id).full_resource_type, "")) == "microsoft.network/virtualnetworks"
    ])
    error_message = "Each private_dns_zones.virtual_network_links virtual_network_id must be a virtual network id (/subscriptions/<id>/resourceGroups/<name>/providers/Microsoft.Network/virtualNetworks/<name>)."
  }

  validation {
    condition = alltrue([
      for name, link in try(var.private_dns_zones.virtual_network_links, {}) :
      contains(["Default", "NxDomainRedirect"], coalesce(link.resolution_policy, "Default"))
    ])
    error_message = "Each private_dns_zones.virtual_network_links resolution_policy must be Default or NxDomainRedirect."
  }
}

variable "private_endpoint" {
  description = <<DESC
The private endpoint that connects the scope to your network (subresource hybridcompute). Only
subnet_id is required.

- subnet_id: the subnet the endpoint takes its addresses from. Microsoft allows one Arc private
  link scope per virtual network.
- name: defaults to pep-<name>. 2 to 64 characters.
- location: defaults to location. Set it to the virtual network's region when that differs from the
  scope's: Microsoft requires the endpoint and its network to share a region.
- resource_group_id: defaults to the scope's resource group, for example to keep endpoints with the
  network instead.
- private_service_connection_name: defaults to the endpoint's name.
- custom_network_interface_name: the endpoint's network interface. Null lets Azure name it.
- private_dns_zone_group_name: the zone group's name when there are zones. Defaults to default, as
  the portal names it.
- ip_configurations: static addresses, one per member of the scope's private link resource, which
  `az network private-link-resource list --id <scope id>` lists as requiredMembers. Empty (the
  default) lets Azure assign them from the subnet.
- ip_version_type: IPv4 (Azure's default), IPv6 or DualStack. The last two need the network set up
  for them; see the azurerm provider's documentation.
- edge_zone: the Azure Edge Zone to deploy to, if any.
- tags: defaults to tags.
- timeouts: create, read, update and delete (for example "30m"). A key left unset uses the
  provider's default.
DESC
  type = object({
    subnet_id                       = string
    name                            = optional(string)
    location                        = optional(string)
    resource_group_id               = optional(string)
    private_service_connection_name = optional(string)
    custom_network_interface_name   = optional(string)
    private_dns_zone_group_name     = optional(string, "default")
    ip_configurations = optional(list(object({
      name               = string
      private_ip_address = string
      member_name        = string
    })), [])
    ip_version_type = optional(string)
    edge_zone       = optional(string)
    tags            = optional(map(string))
    timeouts = optional(object({
      create = optional(string)
      read   = optional(string)
      update = optional(string)
      delete = optional(string)
    }), {})
  })
  nullable = false

  validation {
    condition     = lower(try(provider::azurerm::parse_resource_id(var.private_endpoint.subnet_id).full_resource_type, "")) == "microsoft.network/virtualnetworks/subnets"
    error_message = "private_endpoint.subnet_id must be a subnet id (/subscriptions/<id>/resourceGroups/<name>/providers/Microsoft.Network/virtualNetworks/<name>/subnets/<name>)."
  }

  validation {
    condition     = var.private_endpoint.name == null || can(regex("^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,62}[a-zA-Z0-9_]$", coalesce(var.private_endpoint.name, "-")))
    error_message = "private_endpoint.name must be 2 to 64 letters, numbers, underscores, periods and hyphens, starting with a letter or number and ending with a letter, number or underscore."
  }

  validation {
    condition     = var.private_endpoint.location == null || can(regex("^[a-z][a-z0-9]*$", coalesce(var.private_endpoint.location, "-")))
    error_message = "private_endpoint.location must be an Azure region name in lower case with no spaces, for example ukwest."
  }

  validation {
    condition     = var.private_endpoint.resource_group_id == null || try(provider::azurerm::parse_resource_id(var.private_endpoint.resource_group_id).resource_type, "") == "resourceGroups"
    error_message = "private_endpoint.resource_group_id must be a resource group id of the form /subscriptions/<sub>/resourceGroups/<name>."
  }

  validation {
    condition     = var.private_endpoint.custom_network_interface_name == null || can(regex("^[a-zA-Z0-9]([a-zA-Z0-9_.-]{0,78}[a-zA-Z0-9_])?$", coalesce(var.private_endpoint.custom_network_interface_name, "-")))
    error_message = "private_endpoint.custom_network_interface_name must be 1 to 80 letters, numbers, underscores, periods and hyphens, starting with a letter or number and ending with a letter, number or underscore."
  }

  validation {
    condition     = (var.private_endpoint.private_service_connection_name == null || length(trimspace(coalesce(var.private_endpoint.private_service_connection_name, " "))) > 0) && length(trimspace(var.private_endpoint.private_dns_zone_group_name)) > 0
    error_message = "private_endpoint.private_service_connection_name and private_dns_zone_group_name cannot be empty."
  }

  validation {
    condition = alltrue([
      for ip in var.private_endpoint.ip_configurations :
      length(trimspace(ip.name)) > 0 && length(trimspace(ip.member_name)) > 0 &&
      !strcontains(ip.private_ip_address, "/") &&
      can(cidrhost(strcontains(ip.private_ip_address, ":") ? "${ip.private_ip_address}/128" : "${ip.private_ip_address}/32", 0))
    ])
    error_message = "Each private_endpoint.ip_configurations entry needs a name, a member_name, and a private_ip_address that is a single IP address (no prefix length)."
  }

  validation {
    condition = (
      length(distinct([for ip in var.private_endpoint.ip_configurations : ip.name])) == length(var.private_endpoint.ip_configurations) &&
      length(distinct([for ip in var.private_endpoint.ip_configurations : ip.member_name])) == length(var.private_endpoint.ip_configurations) &&
      length(distinct([for ip in var.private_endpoint.ip_configurations : ip.private_ip_address])) == length(var.private_endpoint.ip_configurations)
    )
    error_message = "private_endpoint.ip_configurations repeats a name, a member_name or an address: each member takes one address of its own."
  }

  validation {
    condition     = var.private_endpoint.ip_version_type == null || contains(["IPv4", "IPv6", "DualStack"], coalesce(var.private_endpoint.ip_version_type, "IPv4"))
    error_message = "private_endpoint.ip_version_type must be IPv4, IPv6 or DualStack."
  }
}

variable "public_network_access_enabled" {
  description = "Whether machines in the scope may also reach Azure Arc's public endpoints. Off by default, so they connect only through the private endpoint; Microsoft's own default is on. Turn it on only for a move from public to private, then off again."
  type        = bool
  default     = false
  nullable    = false
}

variable "resource_group_id" {
  description = "Resource id of the resource group to create the scope in, and by default the private endpoint and any zones the module makes. The name is parsed from it (pass the rg module's ids output)."
  type        = string

  validation {
    condition     = try(provider::azurerm::parse_resource_id(var.resource_group_id).resource_type, "") == "resourceGroups"
    error_message = "resource_group_id must be a resource group id of the form /subscriptions/<sub>/resourceGroups/<name>."
  }
}

variable "tags" {
  description = "Tags for the scope, and by default for the private endpoint and any zones and links the module makes."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "timeouts" {
  description = "The scope's create, read, update and delete timeouts (for example \"30m\"). Each key left unset uses the provider's default. The endpoint, zones and links take their own."
  type = object({
    create = optional(string)
    read   = optional(string)
    update = optional(string)
    delete = optional(string)
  })
  default  = {}
  nullable = false
}
