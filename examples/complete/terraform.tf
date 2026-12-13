terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    azurerm = {
      source = "hashicorp/azurerm"
      # 5.14.0 added ip_version_type to the private endpoint, which the module sets.
      version = ">= 5.14.0, < 6.0.0"
    }
  }

  backend "azurerm" {}
}
