terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/modules/proxmox-container"
}

locals {
  env    = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  common = read_terragrunt_config(find_in_parent_folders("common.hcl")).locals
  images = read_terragrunt_config(find_in_parent_folders("images.hcl")).locals.images
}
