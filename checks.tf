# check blocks run after every plan and apply and warn, without blocking. Each condition here can be
# the right call; the warning makes it a visible one.

# A private DNS zone answers only in the virtual networks linked to it, so zones made with no link
# hold the endpoint's records where no machine looks.
check "made_zones_are_linked" {
  assert {
    condition     = length(local.made_zone_names) == 0 || length(local.made_zone_links) > 0
    error_message = "private_dns_zones makes zones but links them to no virtual network, so nothing resolves the endpoint through them. Add virtual_network_links: the network your DNS resolver or forwarder is in."
  }
}

# With public access on, machines in the scope can still reach Azure Arc over the internet, which a
# private link scope is usually there to stop.
check "public_network_access_is_off" {
  assert {
    condition     = !var.public_network_access_enabled
    error_message = "public_network_access_enabled is true: machines in the scope may still use Azure Arc's public endpoints. Turn it off once every machine reaches the private endpoint."
  }
}
