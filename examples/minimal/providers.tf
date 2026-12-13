provider "azurerm" {
  features {}

  # azurerm 5 registers no resource providers by default. The scope needs Microsoft.HybridCompute;
  # the network, private endpoint and private DNS zones need Microsoft.Network.
  resource_providers_to_register = ["Microsoft.HybridCompute", "Microsoft.Network"]

  storage_use_azuread = true
  use_oidc            = true
}
