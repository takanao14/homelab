include "root" {
  path = find_in_parent_folders("root.hcl")
}

include "base" {
  path   = find_in_parent_folders("base.hcl")
  expose = true
}

inputs = {
  vms = {
    "sssdtest1" = merge(include.base.locals.base_vars, {
      cores      = 4
      memory     = 4096
      on_boot    = true
      bridge     = include.base.locals.common.pve.net10.bridge
      ipv4       = "192.168.10.176/24"
      ipv4gw     = include.base.locals.common.pve.net10.ipv4gw
      cloud_init = { netplan_virtio_static = true }
      disks = {
        scsi0 = merge(include.base.locals.env.disk_defaults, {
          size    = 100
          file_id = "local:iso/ubuntu-26.04-base.img"
        })
      }
    })
    "sssdtest2" = merge(include.base.locals.base_vars, {
      cores   = 4
      memory  = 4096
      on_boot = true
      bridge  = include.base.locals.common.pve.net10.bridge
      ipv4    = "192.168.10.182/24"
      ipv4gw  = include.base.locals.common.pve.net10.ipv4gw
      disks = {
        scsi0 = merge(include.base.locals.env.disk_defaults, {
          size    = 100
          file_id = "local:iso/rocky-10-base.img"
        })
      }
    })
  }
}
