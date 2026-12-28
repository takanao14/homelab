include "root" {
  path = find_in_parent_folders("root.hcl")
}

include "base" {
  path   = find_in_parent_folders("base.hcl")
  expose = true
}

inputs = {
  vms = {
    "debian13" = merge(include.base.locals.base_vars, {
      cores   = 2
      memory  = 4096
      on_boot = true
      bridge  = include.base.locals.common.pve.net10.bridge
      ipv4    = "192.168.10.181/24"
      ipv4gw  = include.base.locals.common.pve.net10.ipv4gw
      disks = {
        scsi0 = merge(include.base.locals.env.disk_defaults, {
          size    = 40
          file_id = "local:iso/debian-13-base.img"
        })
      }
    })
  }
}
