terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/modules/proxmox-vm"
}

locals {
  env    = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  common = read_terragrunt_config(find_in_parent_folders("common.hcl")).locals

  base_vars = merge(local.env.vm_defaults, {
    dns_servers = local.common.dns_internal
    dns_domain  = local.common.dns_domain
  })
}
