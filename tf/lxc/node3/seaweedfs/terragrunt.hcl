include "root" {
  path = find_in_parent_folders("root.hcl")
}

include "base" {
  path   = find_in_parent_folders("base.hcl")
  expose = true
}

inputs = {
  containers = {
    "seaweedfs1" = merge(include.base.locals.env.container_defaults, include.base.locals.images.seaweedfs1, {
      os_recipe_audit = true
      # Large image transfers charge both the page cache and Go heap to the LXC memory limit.
      cores       = 4
      memory      = 8192
      swap        = 4096
      bridge      = include.base.locals.common.node3.net50.bridge
      ipv4        = "192.168.50.31/24"
      ipv4gw      = include.base.locals.common.node3.net50.ipv4gw
      dns_servers = include.base.locals.common.dns_internal
      disks = {
        disk0 = merge(include.base.locals.env.disk_defaults, {
          size = 40
        })
      }
      mount_points = {
        data = {
          # Dedicated object-data volume on the node3 USB SSD.
          volume = "usb-ssd"
          path   = "/var/lib/seaweedfs"
          size   = "200G"
          backup = false
        }
      }
    })
  }
}
