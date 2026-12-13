output "private_dns_zone_ids" {
  description = "Every zone in the private endpoint's DNS zone group, brought or made, as a map of zone name to id. Empty when there is no zone group."
  value       = local.private_dns_zone_ids
}

output "private_dns_zone_virtual_network_link_ids" {
  description = "The virtual network links of the zones the module makes, as a map of \"<zone>|<link name>\" to link id."
  value       = { for key, link in azurerm_private_dns_zone_virtual_network_link.this : key => link.id }
}

output "private_endpoint_custom_dns_configs" {
  description = "The names the private endpoint answers for and their addresses, as a map of FQDN to IP addresses: the records an on-premises DNS server or a hosts file needs when Azure private DNS zones are not used. Azure may leave it empty while a DNS zone group holds the records."
  value       = { for config in azurerm_private_endpoint.this.custom_dns_configs : config.fqdn => config.ip_addresses }
}

output "private_endpoint_id" {
  description = "The id of the private endpoint."
  value       = azurerm_private_endpoint.this.id
}

output "private_endpoint_ip_addresses" {
  description = "Every private IP address of the private endpoint, sorted, as its connection, its custom DNS configs and its DNS zone group's records report them. Empty until the endpoint exists."
  value = sort(distinct(compact(concat(
    [azurerm_private_endpoint.this.private_service_connection[0].private_ip_address],
    flatten([for config in azurerm_private_endpoint.this.custom_dns_configs : config.ip_addresses]),
    flatten([
      for zone in azurerm_private_endpoint.this.private_dns_zone_configs : [
        for record in zone.record_sets : record.ip_addresses
      ]
    ]),
  ))))
}

output "private_link_scope_id" {
  description = "The id of the Azure Arc private link scope: what azcmagent connect --private-link-scope takes, and the libre_devops.azure_arc Ansible role's azure_arc_private_link_scope_id or the azure_arc Puppet class's private_link_scope_id."
  value       = azurerm_arc_private_link_scope.this.id
}

output "private_link_scope_location" {
  description = "The scope's region. Machines that use the scope must connect to the same region (azcmagent connect --location)."
  value       = azurerm_arc_private_link_scope.this.location
}

output "private_link_scope_name" {
  description = "The name of the Azure Arc private link scope."
  value       = azurerm_arc_private_link_scope.this.name
}
