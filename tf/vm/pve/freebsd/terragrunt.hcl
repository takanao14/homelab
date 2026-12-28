include "root" {
  path = find_in_parent_folders("root.hcl")
}

include "base" {
  path   = find_in_parent_folders("base.hcl")
  expose = true
}

locals {
  freebsd = read_terragrunt_config("${get_terragrunt_dir()}/cloudinit.hcl")

  user_config = merge(local.freebsd.locals.user_config, {
    hostname = "freebsd"
    fqdn     = "freebsd.${include.base.locals.common.dns_domain}"
  })
  user_data = format("#cloud-config\n%s", yamlencode(local.user_config))
}

inputs = {
  vms = {
    "freebsd" = merge(include.base.locals.env.vm_defaults, {
      cores            = 2
      memory           = 4096
      on_boot          = true
      started          = true
      qemu_guest_agent = false
      os_type          = "other"
      bridge           = include.base.locals.common.pve.net10.bridge
      config_interface = "ide2"
      disks = {
        scsi0 = merge(include.base.locals.env.disk_defaults, {
          size    = 40
          file_id = "local:iso/freebsd-15.2-cloudinit-ufs.img"
        })
      }
      cloud_init = {
        type      = "nocloud"
        user_data = local.user_data
        network_data = yamlencode({
          version = 2
          ethernets = {
            vtnet0 = merge(local.freebsd.locals.ethernet_config, {
              addresses = ["192.168.10.183/24"]
            })
          }
        })
      }
    })
  }
}
