packer {
  required_plugins {
    qemu = {
      # renovate: datasource=github-releases depName=hashicorp/packer-plugin-qemu
      version = "1.1.8"
      source  = "github.com/hashicorp/qemu"
    }
  }
}

# Output settings from build.sh

variable "output_directory" {
  type        = string
  description = "Directory where the built image will be stored"
}

variable "vm_name" {
  type        = string
  description = "Name of the output VM image file"
}

variable "image_name" {
  type        = string
  description = "Name of the final image file after compression"
}

variable "user_password" {
  type        = string
  sensitive   = true
  description = "Password for the default user account (used in Cloud-Init)"
}

# Cloud-init SSH key; empty reads the builder key, while CI passes a validation stub.
variable "ssh_pubkey" {
  type        = string
  default     = ""
  description = "SSH public key for the default user (empty = read ~/.ssh/id_ed25519.pub)"
}

# Target settings from vars/<target>.pkrvars.hcl

variable "iso_url" {
  type        = string
  description = "Upstream cloud image URL"
}

variable "iso_checksum" {
  type        = string
  description = "Upstream image checksum (file:<url> form)"
}

variable "ssh_username" {
  type        = string
  description = "Default user of the upstream cloud image"
}

variable "distro" {
  type        = string
  description = "cloud-init template directory under cinit/"
}

variable "provision_scripts" {
  type        = list(string)
  description = "Distro-specific provisioners, run in order (cleanup excluded)"
}

variable "cleanup_script" {
  type        = string
  description = "Cleanup script run last (purges caches, cloud-init data, build user)"
}

variable "machine_profile" {
  type        = string
  default     = "server"
  description = "Image role: server (headless) or desktop (adds GUI components)"

  validation {
    condition     = contains(["server", "desktop"], var.machine_profile)
    error_message = "The machine_profile variable must be server or desktop."
  }
}

variable "install_toolchain" {
  type        = bool
  default     = true
  description = "Install the shared CLI toolchain (false for base images or unsupported distros)"
}

variable "disk_size" {
  type        = string
  default     = "10G"
  description = "Disk size of the built image"
}

locals {
  ssh_pubkey = var.ssh_pubkey != "" ? var.ssh_pubkey : file("~/.ssh/id_ed25519.pub")
}

source "qemu" "custom" {
  iso_url      = var.iso_url
  iso_checksum = var.iso_checksum
  disk_image   = true

  cpus      = 2
  memory    = 2048
  cpu_model = "host"

  output_directory = var.output_directory
  vm_name          = var.vm_name
  format           = "qcow2"
  disk_size        = var.disk_size
  accelerator      = "kvm"

  ssh_username   = var.ssh_username
  ssh_agent_auth = true
  ssh_timeout    = "15m"

  cd_content = {
    "/user-data" = templatefile("./cinit/${var.distro}/user-data.pkrtpl.hcl", {
      ssh_username  = var.ssh_username
      ssh_pubkey    = local.ssh_pubkey
      user_password = var.user_password
    }),
    "/meta-data" = file("./cinit/${var.distro}/meta-data")
  }
  cd_label = "cidata"

  headless = true
}

build {
  sources = ["source.qemu.custom"]

  # Both image installers and provision.sh on the deployed VM read this role.
  provisioner "shell" {
    inline = [
      "sudo install -d -m 0755 /etc/provisioning",
      "printf '%s\\n' '${var.machine_profile}' | sudo tee /etc/provisioning/machine-profile.local >/dev/null",
      "sudo chmod 0644 /etc/provisioning/machine-profile.local",
    ]
  }

  provisioner "shell" {
    scripts          = var.provision_scripts
    environment_vars = ["DEBIAN_FRONTEND=noninteractive"]
    execute_command  = "chmod +x {{ .Path }}; sudo -n bash -c '{{ .Vars }} {{ .Path }}'"
  }

  # Stage vendored installers to avoid fetching them from GitHub during provisioning.
  provisioner "file" {
    source      = "../scripts/install"
    destination = "/tmp"
  }

  provisioner "file" {
    source      = "files/kitty.conf"
    destination = "/tmp/kitty.conf"
  }

  provisioner "shell" {
    script          = "scripts/common/toolchain.sh"
    execute_command = "TOOL_MACHINE_PROFILE=${var.machine_profile} INSTALL_TOOLCHAIN=${var.install_toolchain} bash '{{ .Path }}'"
  }

  provisioner "shell" {
    script           = var.cleanup_script
    environment_vars = ["DEBIAN_FRONTEND=noninteractive"]
    execute_command  = "chmod +x {{ .Path }}; sudo -n bash -c '{{ .Vars }} {{ .Path }}'"
  }

  # The overlay needs up to the virtual disk size; /tmp is often too small, and
  # build.sh deletes output_directory after each build.
  post-processor "shell-local" {
    inline = [
      "TMPDIR=${abspath(var.output_directory)} virt-sparsify --compress ${var.output_directory}/${var.vm_name} ${var.image_name}",
    ]
  }
}
