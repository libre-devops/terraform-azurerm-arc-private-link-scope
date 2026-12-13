locals {
  resource_group_name = provider::azurerm::parse_resource_id(var.resource_group_id).resource_group_name

  private_endpoint_name = var.private_endpoint.name != null ? var.private_endpoint.name : "pep-${var.name}"
  private_endpoint_resource_group_name = (
    var.private_endpoint.resource_group_id != null
    ? provider::azurerm::parse_resource_id(var.private_endpoint.resource_group_id).resource_group_name
    : local.resource_group_name
  )

  # The zones the module makes, where, and the networks they are linked to: all empty when
  # private_dns_zones is null. Conditionals rather than try(), which turns a value holding anything
  # unknown (a network made in the same apply) wholly unknown, and so would the for_each keys.
  made_zone_names = var.private_dns_zones != null ? sort(var.private_dns_zones.zone_names) : []
  made_zones_resource_group_name = (
    var.private_dns_zones == null ? local.resource_group_name :
    var.private_dns_zones.resource_group_id == null ? local.resource_group_name :
    provider::azurerm::parse_resource_id(var.private_dns_zones.resource_group_id).resource_group_name
  )
  made_zones_tags = (
    var.private_dns_zones == null ? var.tags :
    var.private_dns_zones.tags == null ? var.tags :
    var.private_dns_zones.tags
  )
  made_zone_links = var.private_dns_zones != null ? var.private_dns_zones.virtual_network_links : {}

  # One link per zone made and network named, keyed "<zone>|<link>". Only names go into the keys,
  # never a virtual network id, so the keys are known at plan.
  made_zone_link_keys = {
    for pair in setproduct(local.made_zone_names, sort(keys(local.made_zone_links))) :
    "${pair[0]}|${pair[1]}" => { zone_name = pair[0], link_name = pair[1] }
  }

  # Every zone in the DNS zone group, brought or made, by name. The names are known at plan, so
  # whether there is a zone group is too; ids of zones made in this apply are not, which is fine.
  private_dns_zone_ids = merge(
    var.private_dns_zone_ids,
    { for name, zone in azurerm_private_dns_zone.this : name => zone.id },
  )
}
