include "root" {
  path = find_in_parent_folders("root.hcl")
}

include "base" {
  path   = find_in_parent_folders("base.hcl")
  expose = true
}

inputs = {
  vms = {
    "openbao1" = merge(include.base.locals.base_vars, {
      os_recipe_audit = true
      cores           = 1
      memory          = 1024
      bridge          = include.base.locals.common.node2.net40.bridge
      ipv4            = "192.168.40.30/24"
      ipv4gw          = include.base.locals.common.node2.net40.ipv4gw
      disks = {
        scsi0 = merge(include.base.locals.env.disk_defaults, {
          size    = 16
          file_id = "local:iso/debian-13-base.img"
        })
      }
    })
  }
}
