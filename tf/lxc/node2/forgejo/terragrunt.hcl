include "root" {
  path = find_in_parent_folders("root.hcl")
}

include "base" {
  path   = find_in_parent_folders("base.hcl")
  expose = true
}

inputs = {
  containers = {
    "forgejo1" = merge(include.base.locals.env.container_defaults, include.base.locals.images.forgejo1, {
      os_recipe_audit = true
      cores           = 2
      memory          = 2048
      bridge          = include.base.locals.common.node2.net10.bridge
      ipv4            = "192.168.10.245/24"
      ipv4gw          = include.base.locals.common.node2.net10.ipv4gw
      dns_servers     = include.base.locals.common.dns_internal
      disks = {
        disk0 = merge(include.base.locals.env.disk_defaults, {
          size = 150
        })
      }
    })
  }
}
