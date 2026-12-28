include "root" {
  path = find_in_parent_folders("root.hcl")
}

include "base" {
  path   = find_in_parent_folders("base.hcl")
  expose = true
}

inputs = {
  vms = {
    "idp1" = merge(include.base.locals.base_vars, {
      os_recipe_audit = true
      cores           = 2
      memory          = 2048
      bridge          = include.base.locals.common.node3.net10.bridge
      ipv4            = "192.168.10.248/24"
      ipv4gw          = include.base.locals.common.node3.net10.ipv4gw
      disks = {
        scsi0 = merge(include.base.locals.env.disk_defaults, {
          size    = 20
          file_id = "local:iso/debian-13-base.img"
        })
      }
    })
  }
}
