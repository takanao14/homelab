# grub_console Role

Keeps the VGA console readable on Debian VMs that have a serial port. Other
distributions are left unchanged. The setting takes effect at the next boot.

Run [playbooks/common/grub_console.yaml](../../playbooks/common/grub_console.yaml).
New Debian images get the same setting from
[packer/scripts/debian/grub-console.sh](../../../packer/scripts/debian/grub-console.sh).
