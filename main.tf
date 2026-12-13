# An Azure Arc private link scope, the private endpoint that brings it into a network, and the DNS
# zone group that publishes the endpoint's addresses in the Arc private DNS zones, brought by the
# caller or made here. Machines join the scope when they connect (azcmagent connect
# --private-link-scope <the scope's id>); nothing here touches a machine.
resource "azurerm_arc_private_link_scope" "this" {
  name                          = var.name
  resource_group_name           = local.resource_group_name
  location                      = var.location
  public_network_access_enabled = var.public_network_access_enabled
  tags                          = var.tags

  timeouts {
    create = var.timeouts.create
    read   = var.timeouts.read
    update = var.timeouts.update
    delete = var.timeouts.delete
  }
}

resource "azurerm_private_endpoint" "this" {
  name                          = local.private_endpoint_name
  resource_group_name           = local.private_endpoint_resource_group_name
  location                      = var.private_endpoint.location != null ? var.private_endpoint.location : var.location
  subnet_id                     = var.private_endpoint.subnet_id
  custom_network_interface_name = var.private_endpoint.custom_network_interface_name
  edge_zone                     = var.private_endpoint.edge_zone
  ip_version_type               = var.private_endpoint.ip_version_type
  tags                          = var.private_endpoint.tags != null ? var.private_endpoint.tags : var.tags

  # The module makes the scope it connects to, so the connection is approved as it is made.
  private_service_connection {
    name                           = var.private_endpoint.private_service_connection_name != null ? var.private_endpoint.private_service_connection_name : local.private_endpoint_name
    private_connection_resource_id = azurerm_arc_private_link_scope.this.id
    subresource_names              = ["hybridcompute"]
    is_manual_connection           = false
  }

  dynamic "ip_configuration" {
    for_each = var.private_endpoint.ip_configurations

    content {
      name               = ip_configuration.value.name
      private_ip_address = ip_configuration.value.private_ip_address
      member_name        = ip_configuration.value.member_name
      subresource_name   = "hybridcompute"
    }
  }

  # Only when there are zones: without them the caller's own DNS holds the records
  # (see the private_endpoint_custom_dns_configs output).
  dynamic "private_dns_zone_group" {
    for_each = length(local.private_dns_zone_ids) > 0 ? [local.private_dns_zone_ids] : []

    content {
      name                 = var.private_endpoint.private_dns_zone_group_name
      private_dns_zone_ids = [for zone in sort(keys(private_dns_zone_group.value)) : private_dns_zone_group.value[zone]]
    }
  }

  timeouts {
    create = var.private_endpoint.timeouts.create
    read   = var.private_endpoint.timeouts.read
    update = var.private_endpoint.timeouts.update
    delete = var.private_endpoint.timeouts.delete
  }

  lifecycle {
    # The default name is derived from the scope's, which allows characters and lengths an endpoint
    # does not.
    precondition {
      condition     = can(regex("^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,62}[a-zA-Z0-9_]$", local.private_endpoint_name))
      error_message = "The private endpoint's name, ${local.private_endpoint_name}, must be 2 to 64 letters, numbers, underscores, periods and hyphens, starting with a letter or number and ending with a letter, number or underscore. Set private_endpoint.name."
    }
  }
}

# Private DNS zones are global, so they take no location. The body reads private_dns_zones directly:
# there are no instances when it is null.
resource "azurerm_private_dns_zone" "this" {
  for_each = toset(local.made_zone_names)

  name                = each.value
  resource_group_name = local.made_zones_resource_group_name
  tags                = local.made_zones_tags

  dynamic "soa_record" {
    for_each = var.private_dns_zones.soa_record != null ? [var.private_dns_zones.soa_record] : []

    content {
      email        = soa_record.value.email
      expire_time  = soa_record.value.expire_time
      minimum_ttl  = soa_record.value.minimum_ttl
      refresh_time = soa_record.value.refresh_time
      retry_time   = soa_record.value.retry_time
      ttl          = soa_record.value.ttl
      tags         = soa_record.value.tags != null ? soa_record.value.tags : local.made_zones_tags
    }
  }

  timeouts {
    create = var.private_dns_zones.timeouts.create
    read   = var.private_dns_zones.timeouts.read
    update = var.private_dns_zones.timeouts.update
    delete = var.private_dns_zones.timeouts.delete
  }
}

resource "azurerm_private_dns_zone_virtual_network_link" "this" {
  for_each = local.made_zone_link_keys

  name                = each.value.link_name
  private_dns_zone_id = azurerm_private_dns_zone.this[each.value.zone_name].id
  virtual_network_id  = local.made_zone_links[each.value.link_name].virtual_network_id
  # Auto-registration is for a zone that holds a network's own machines. A private link zone holds
  # only the endpoint's records, which the zone group writes.
  registration_enabled = false
  resolution_policy    = local.made_zone_links[each.value.link_name].resolution_policy
  tags                 = local.made_zone_links[each.value.link_name].tags != null ? local.made_zone_links[each.value.link_name].tags : local.made_zones_tags

  timeouts {
    create = local.made_zone_links[each.value.link_name].timeouts.create
    read   = local.made_zone_links[each.value.link_name].timeouts.read
    update = local.made_zone_links[each.value.link_name].timeouts.update
    delete = local.made_zone_links[each.value.link_name].timeouts.delete
  }
}
