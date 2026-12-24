# The secure default of this module's Azure Arc private link scopes. In an HCP Terraform or Terraform
# Enterprise policy set it checks every azurerm_arc_private_link_scope in a plan, whichever module or
# resource block it comes from.
policy {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 5.14.0, < 6.0.0"
    }
  }
}

resource_policy "azurerm_arc_private_link_scope" "public_network_access_off" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.public_network_access_enabled == false
    error_message = "Set public_network_access_enabled to false, so that machines in the scope reach Azure Arc only through its private endpoint. Ignore this while machines are moving from public to private access."
  }
}
