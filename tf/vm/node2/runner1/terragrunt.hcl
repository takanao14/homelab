include "root" {
  path = find_in_parent_folders("root.hcl")
}

include "base" {
  path   = find_in_parent_folders("base.hcl")
  expose = true
}

inputs = {
  vms = {
    "runner1" = merge(include.base.locals.base_vars, {
      os_recipe_audit = true
      cores           = 2
      memory          = 4096
      bridge          = include.base.locals.common.node2.net10.bridge
      ipv4            = "192.168.10.246/24"
      cloud_init      = { netplan_virtio_static = true }
      ipv4gw          = include.base.locals.common.node2.net10.ipv4gw
      disks = {
        scsi0 = merge(include.base.locals.env.disk_defaults, {
          size    = 80
          file_id = "local:iso/ubuntu-26.04-base.img"
        })
      }
    })
  }
}
