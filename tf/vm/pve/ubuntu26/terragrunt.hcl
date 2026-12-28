include "root" {
  path = find_in_parent_folders("root.hcl")
}

include "base" {
  path   = find_in_parent_folders("base.hcl")
  expose = true
}

inputs = {
  vms = {
    "ubuntu26" = merge(include.base.locals.base_vars, {
      cores      = 4
      memory     = 8192
      on_boot    = true
      bridge     = include.base.locals.common.pve.net10.bridge
      ipv4       = "192.168.10.178/24"
      ipv4gw     = include.base.locals.common.pve.net10.ipv4gw
      cloud_init = { netplan_virtio_static = true }
      disks = {
        scsi0 = merge(include.base.locals.env.disk_defaults, {
          size    = 80
          file_id = "local:iso/ubuntu-26.04-desktop.img"
        })
      }
    })
  }
}
