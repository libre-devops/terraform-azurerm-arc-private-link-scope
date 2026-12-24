policytest {
  targets = ["arc_private_link_scope.policy.hcl"]
}

# What the module builds when only the required inputs are given.
resource "azurerm_arc_private_link_scope" "module_defaults" {
  attrs = {
    public_network_access_enabled = false
  }
}

resource "azurerm_arc_private_link_scope" "public_access_allowed" {
  expect_failure = true
  attrs = {
    public_network_access_enabled = true
  }
}
