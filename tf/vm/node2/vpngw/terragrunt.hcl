include "root" {
  path = find_in_parent_folders("root.hcl")
}

include "base" {
  path   = find_in_parent_folders("base.hcl")
  expose = true
}

inputs = {
  vms = {
    "vpngw" = merge(include.base.locals.base_vars, {
      os_recipe_audit = true
      cores           = 2
      memory          = 1024
      bridge          = include.base.locals.common.node2.net10.bridge
      ipv4            = "192.168.10.3/24"
      ipv4gw          = include.base.locals.common.node2.net10.ipv4gw
      disks = {
        scsi0 = merge(include.base.locals.env.disk_defaults, {
          size    = 10
          file_id = "local:iso/debian-13-base.img"
        })
      }
    })
  }
}
