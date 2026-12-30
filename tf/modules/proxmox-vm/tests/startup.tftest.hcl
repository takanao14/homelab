mock_provider "proxmox" {}
mock_provider "proxmox" {
  alias = "snippets"
}
mock_provider "local" {
  mock_data "local_file" {
    defaults = {
      content = "ssh-ed25519 test"
    }
  }
}

variables {
  password       = "test"
  ssh_public_key = "/test"
}

run "startup_order" {
  command = plan
  variables {
    vms = {
      for name, startup in {
        delayed   = { order = 2, up_delay = 240 }
        last      = { order = 3 }
        unordered = null
        } : name => {
        node_name        = "test"
        config_datastore = "local-zfs"
        cores            = 2
        memory           = 1024
        qemu_guest_agent = false
        on_boot          = true
        startup          = startup
        username         = "test"
        ipv4             = "dhcp"
        bridge           = "vmbr0"
        os_type          = "other"
        disks            = {}
      }
    }
  }
  assert {
    condition = (
      one(proxmox_virtual_environment_vm.vm["delayed"].startup).order == 2 &&
      one(proxmox_virtual_environment_vm.vm["delayed"].startup).up_delay == 240 &&
      one(proxmox_virtual_environment_vm.vm["last"].startup).order == 3 &&
      length(proxmox_virtual_environment_vm.vm["unordered"].startup) == 0
    )
    error_message = "Startup order and delay must reach the VM only when set."
  }
}
