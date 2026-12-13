<!--
  Header for the complete example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Complete example

The module as a hub-and-spoke estate would use it. Two networks: the hub, where the private endpoint
goes, and a second standing in for the network a DNS resolver sits in. The two server zones,
`privatelink.his.arc.azure.com` and `privatelink.guestconfiguration.azure.com`, are made centrally by
[terraform-azurerm-private-dns-zone](https://github.com/libre-devops/terraform-azurerm-private-dns-zone)
and brought by id; the module makes only `privatelink.dp.kubernetesconfiguration.azure.com`, linked
to both networks, one link falling back to public DNS. Every other input is set: names for the
endpoint, its connection, network interface and zone group, a separate resource group for the zones,
tags, an SOA record and timeouts.

Two inputs are left out. Static addresses (`private_endpoint.ip_configurations`) need one address per
member of the scope's private link resource, which `az network private-link-resource list --id <scope
id>` lists once the scope exists; the tests cover them. An edge zone does not exist in the example's
regions.

The environment comes from the Terraform workspace (`terraform.workspace`), not a variable. Run it
with `just e2e complete`, which applies the stack then always destroys it.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
