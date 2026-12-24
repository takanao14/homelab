mock_provider "proxmox" {}
mock_provider "local" {
  mock_data "local_file" {
    defaults = { content = "ssh-ed25519 test" }
  }
}

variables {
  password       = "test-only"
  ssh_public_key = "/unused"
  containers = {
    existing = {
      node_name    = "test"
      unprivileged = true
      nesting      = false
      ipv4         = "192.0.2.3/24"
      ipv4gw       = "192.0.2.1"
      bridge       = "vmbr0"
      ifname       = "eth0"
      dns_servers  = ["192.0.2.53"]
      os_template  = "local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst"
      os_type      = "debian"
      cores        = 1
      memory       = 512
      on_boot      = false
      disks        = { disk0 = { datastore_id = "local-zfs", size = 8 } }
    }
  }
}

run "create" {
  command = apply
}

run "change_shared_inputs" {
  command = apply
  variables {
    containers = {
      for name in ["existing", "new"] : name => {
        node_name    = "test"
        unprivileged = true
        nesting      = false
        ipv4         = "192.0.2.3/24"
        ipv4gw       = "192.0.2.1"
        bridge       = "vmbr0"
        ifname       = "eth0"
        dns_servers  = ["192.0.2.53"]
        os_template  = "local:vztmpl/ubuntu-26.04-standard_26.04-1_amd64.tar.zst"
        os_type      = "ubuntu"
        cores        = 1
        memory       = 1024
        on_boot      = false
        disks        = { disk0 = { datastore_id = "local-zfs", size = 8 } }
      }
    }
  }

  # The mock provider does not model ForceNew, so assert that no template change reaches it.
  assert {
    condition = proxmox_virtual_environment_container.container["existing"].operating_system[0] == {
      template_file_id = "local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst", type = "debian"
    }
    error_message = "Existing containers must keep the OS inputs they were created with."
  }
  assert {
    condition     = proxmox_virtual_environment_container.container["existing"].memory[0].dedicated == 1024
    error_message = "Other changes must still reach existing containers."
  }
  assert {
    condition = proxmox_virtual_environment_container.container["new"].operating_system[0] == {
      template_file_id = "local:vztmpl/ubuntu-26.04-standard_26.04-1_amd64.tar.zst", type = "ubuntu"
    }
    error_message = "New containers must use the current template."
  }
}

run "explicit_replacement" {
  command = apply
  plan_options {
    replace = [proxmox_virtual_environment_container.container["existing"]]
  }
  variables {
    containers = {
      for name in ["existing", "new"] : name => {
        node_name    = "test"
        unprivileged = true
        nesting      = false
        ipv4         = "192.0.2.3/24"
        ipv4gw       = "192.0.2.1"
        bridge       = "vmbr0"
        ifname       = "eth0"
        dns_servers  = ["192.0.2.53"]
        os_template  = "local:vztmpl/debian-14-standard_14.0-1_amd64.tar.zst"
        os_type      = "debian"
        cores        = 1
        memory       = 1024
        on_boot      = false
        disks        = { disk0 = { datastore_id = "local-zfs", size = 8 } }
      }
    }
  }

  assert {
    condition = proxmox_virtual_environment_container.container["existing"].operating_system[0] == {
      template_file_id = "local:vztmpl/debian-14-standard_14.0-1_amd64.tar.zst", type = "debian"
    }
    error_message = "An explicit replacement must use the current template."
  }
  # A recreated peer would pick up the current template too.
  assert {
    condition = proxmox_virtual_environment_container.container["new"].operating_system[0] == {
      template_file_id = "local:vztmpl/ubuntu-26.04-standard_26.04-1_amd64.tar.zst", type = "ubuntu"
    }
    error_message = "Replacing one container must leave its peer in place."
  }
}
