resource "proxmox_virtual_environment_vm" "vm" {
  for_each = var.vms

  name      = each.key
  node_name = each.value.node_name

  stop_on_destroy = true

  # Shared by production guests, so never reboot them as a side effect of apply.
  reboot_after_update = false

  agent {
    enabled = each.value.qemu_guest_agent
  }

  on_boot = each.value.on_boot
  started = each.value.started

  dynamic "startup" {
    for_each = each.value.startup[*]
    content {
      order    = startup.value.order
      up_delay = startup.value.up_delay
    }
  }

  cpu {
    cores = each.value.cores
    type  = "host"
  }

  memory {
    dedicated = each.value.memory
    floating  = each.value.balloon ? each.value.memory : 0
  }

  bios    = "ovmf"
  machine = "q35"

  operating_system {
    type = each.value.os_type
  }

  scsi_hardware = each.value.scsi_hardware

  dynamic "disk" {
    for_each = each.value.disks
    content {
      datastore_id = disk.value.datastore_id
      file_id      = disk.value.file_id
      interface    = disk.key
      size         = disk.value.size
      cache        = disk.value.cache
      file_format  = disk.value.file_format
      ssd          = disk.value.ssd
      discard      = disk.value.discard
      iothread     = true
    }
  }

  efi_disk {
    datastore_id = each.value.config_datastore
    type         = "4m"
  }

  network_device {
    bridge = each.value.bridge
    model  = "virtio"
    mtu    = 1 # Inherit MTU from bridge
  }

  # Cloud images use ttyS0 as the console and retry its getty forever without a port.
  serial_device {}

  dynamic "hostpci" {
    for_each = each.value.pci_devices
    content {
      device  = hostpci.key
      id      = hostpci.value.id
      mapping = hostpci.value.mapping
      pcie    = hostpci.value.pcie
      rombar  = hostpci.value.rombar
    }
  }

  lifecycle {
    ignore_changes = [
      disk[0].file_id, # file_id is cleared by Proxmox after VM creation
      initialization,  # snippet content still reaches the guest at its next start; see tf/README.md
    ]
  }

  initialization {
    datastore_id         = each.value.config_datastore
    interface            = each.value.config_interface
    type                 = each.value.cloud_init.type
    user_data_file_id    = try(module.cloudinit_snippets[each.key].file_ids["user"], null)
    network_data_file_id = try(module.cloudinit_snippets[each.key].file_ids["network"], null)

    dynamic "ip_config" {
      for_each = local.network_data[each.key] == null ? [each.value] : []
      content {
        ipv4 {
          address = ip_config.value.ipv4
          gateway = ip_config.value.ipv4gw
        }
      }
    }

    dynamic "dns" {
      for_each = local.network_data[each.key] == null ? [each.value] : []
      content {
        domain  = dns.value.dns_domain
        servers = dns.value.dns_servers
      }
    }

    dynamic "user_account" {
      for_each = each.value.cloud_init.user_data == null ? [each.value] : []
      content {
        username = user_account.value.username
        password = var.password
        keys     = local.ssh_authorized_keys
      }
    }
  }
}
