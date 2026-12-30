include "root" {
  path = find_in_parent_folders("root.hcl")
}

include "base" {
  path   = find_in_parent_folders("base.hcl")
  expose = true
}

inputs = {
  vms = {
    "imagebuilder1" = merge(include.base.locals.base_vars, {
      cores      = 4
      memory     = 8192
      on_boot    = true
      startup    = { order = 6 }
      bridge     = include.base.locals.common.pve.net20.bridge
      ipv4       = "192.168.20.25/24"
      ipv4gw     = include.base.locals.common.pve.net20.ipv4gw
      cloud_init = { netplan_virtio_static = true }
      disks = {
        scsi0 = merge(include.base.locals.env.disk_defaults, {
          size    = 200
          file_id = "local:iso/ubuntu-26.04-tool.img"
        })
      }
    })
  }
}
