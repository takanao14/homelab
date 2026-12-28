locals {
  vm_defaults = {
    node_name        = "pve"
    config_datastore = "local-zfs"
    username         = regex("^\\S+$", get_env("TF_VM_USERNAME"))
    scsi_hardware    = "virtio-scsi-single"
    qemu_guest_agent = true
    on_boot          = false
    os_type          = "l26"
  }
  # Seconds before pve starts the next guest: concurrent boots saturate its HDD mirror (ADR-0032).
  startup_delay = 240
  disk_defaults = {
    datastore_id = "local-zfs"
    cache        = "writeback"
  }
}
