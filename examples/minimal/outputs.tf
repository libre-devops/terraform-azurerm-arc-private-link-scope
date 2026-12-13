output "private_dns_zone_ids" {
  description = "The zones in the endpoint's DNS zone group, by name."
  value       = module.arc_private_link_scope.private_dns_zone_ids
}

output "private_endpoint_id" {
  description = "The id of the private endpoint."
  value       = module.arc_private_link_scope.private_endpoint_id
}

output "private_endpoint_ip_addresses" {
  description = "The private endpoint's IP addresses."
  value       = module.arc_private_link_scope.private_endpoint_ip_addresses
}

output "private_link_scope_id" {
  description = "The scope's id, for azcmagent connect --private-link-scope."
  value       = module.arc_private_link_scope.private_link_scope_id
}

output "private_link_scope_name" {
  description = "The scope's name."
  value       = module.arc_private_link_scope.private_link_scope_name
}
