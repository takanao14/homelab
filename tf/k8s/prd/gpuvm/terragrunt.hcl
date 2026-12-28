include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "${get_parent_terragrunt_dir()}/modules/proxmox-vm"
}

locals {
  env    = read_terragrunt_config("${get_terragrunt_dir()}/env.hcl")
  common = read_terragrunt_config(find_in_parent_folders("common.hcl"))

  base_vars = merge(local.env.locals.vm_defaults, {
    dns_servers = local.common.locals.dns_internal
    dns_domain  = local.common.locals.dns_domain
  })
}

inputs = {
  vms = {
    "gpuvm1" = merge(local.base_vars, {
      os_recipe_audit = true
      cores           = 8
      memory          = 32768
      startup         = { order = 2, up_delay = 240 } # Order shared with tf/vm/pve.
      bridge          = local.common.locals.pve.net20.bridge
      ipv4            = "192.168.20.22/24"
      ipv4gw          = local.common.locals.pve.net20.ipv4gw
      cloud_init      = { netplan_virtio_static = true }
      disks = {
        scsi0 = merge(local.env.locals.disk_defaults, {
          size    = 200
          file_id = "local:iso/ubuntu-26.04-base.img"
        })
        scsi1 = merge(local.env.locals.disk_defaults, {
          size = 300
        })
      }
      pci_devices = {
        "hostpci0" = {
          mapping = "radeon"
          pcie    = true
          rombar  = true
        }
      }
    })
  }
}
