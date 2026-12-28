include "root" {
  path = find_in_parent_folders("root.hcl")
}

include "base" {
  path   = find_in_parent_folders("base.hcl")
  expose = true
}

inputs = {
  containers = {
    "resolver2" = merge(include.base.locals.env.container_defaults, include.base.locals.images.resolver2, {
      os_recipe_audit = true
      cores           = 2
      memory          = 1024
      bridge          = include.base.locals.common.node3.net10.bridge
      ipv4            = "192.168.10.237/24"
      ipv4gw          = include.base.locals.common.node3.net10.ipv4gw
      dns_servers     = include.base.locals.common.dns_external
      disks = {
        disk0 = merge(include.base.locals.env.disk_defaults, {
          size = 4
        })
      }
    })
  }
}
