packer {
  required_plugins {
    amazon = {
      version = "~> 1.0"
      source  = "github.com/hashicorp/amazon"
    }
  }
}

# Declare the ami_date variable
variable "ami_date" {
  type    = string
  default = ""  # Optional default value (if needed)
}



variable "aws_region" {
  type = string
}

variable "source_ami" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "security_group_id" {
  type = string
}

variable "ssh_keys_to_copy" {
  type = string
  default = "[]" # Default to an empty JSON array string
}

variable "user_home_dir" {
  type = string
}

source "amazon-ebs" "ubuntu" {
  ami_name      = "AppServer-${var.ami_date}"
  instance_type = "t3.small" # t3: available in ALL regions incl. newer ones (ap-south-2 has no t2 family — bakes there failed with "Unsupported configuration")
  region        = var.aws_region

  # Packer now requires either source_ami or source_ami_filter.
  # Since source_ami is provided as a variable, we don't need source_ami_filter.
  # The owner is implicitly handled by the SSM parameter store lookup.
  associate_public_ip_address = "true"
  # source_ami                  = var.source_ami # Commented out to use source_ami_filter

  source_ami_filter {
    filters = {
      name                = "ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"
      root-device-type    = "ebs"
      virtualization-type = "hvm"
    }
    most_recent = true
    owners      = ["099720109477"] # Canonical's owner ID for Ubuntu AMIs
  }

  vpc_id                      = var.vpc_id
  subnet_id                   = var.subnet_id
  ssh_interface               = "public_ip"
  security_group_id           = var.security_group_id
  ssh_username                = "ubuntu"
  ssh_timeout                 = "15m" # Increase SSH timeout to 15 minutes
  ssh_clear_authorized_keys   = true # Clear authorized keys on the instance

   # Add tags for the AMI
  tags = {
    "Name"         = "AppServer"
    "CreatedBy"    = "Packer"
  }
  user_data = <<EOF
#!/bin/bash
# Disable UFW (Uncomplicated Firewall)
ufw disable

# Ensure SSH service is running
systemctl enable ssh
systemctl start ssh
EOF
}

build {
  name = "AppServer"
  sources = [
    "source.amazon-ebs.ubuntu"
  ]

  # Setup .ssh directory and permissions
  provisioner "shell" {
    execute_command = "chmod +x {{.Path}}; {{.Path}}"

    inline = [

      "mkdir -p /home/ubuntu/.ssh",
      "chmod 700 /home/ubuntu/.ssh",
      "chown ubuntu:ubuntu /home/ubuntu/.ssh",

      "export DEBIAN_FRONTEND='noninteractive'",
      "sudo rm -r /var/lib/apt/lists/*",
      "sudo apt update",
      "sudo apt-get update",
      "sudo apt-get upgrade --yes",
      "sudo apt-get install --yes zsh",


      // Install OhMyZsh
      # Install Oh My Zsh for ubuntu user and set it as default shell
      "sudo -u ubuntu sh -c 'RUNZSH=no CHSH=no KEEP_ZSHRC=yes sh -c \"$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)\"'",
      "sudo cp /home/ubuntu/.oh-my-zsh/templates/zshrc.zsh-template /home/ubuntu/.zshrc",
      "sudo chown ubuntu:ubuntu /home/ubuntu/.zshrc",
      "sudo chsh -s $(which zsh) ubuntu",

      // microsoft fonts - tbd
      "echo INSTALLING- MS Fonts",
      "echo ttf-mscorefonts-installer msttcorefonts/accepted-mscorefonts-eula select true | sudo debconf-set-selections",
      "sudo apt-get install --yes ttf-mscorefonts-installer",

      // Pandoc for DOCX export with charts — baked here so IRM:setup's
      // apt install is a fast no-op during DR rebuilds (a fresh instance's
      // unattended-upgrades holds the dpkg lock for minutes; found by drill)
      "echo INSTALLING- Pandoc",
      "sudo apt-get install --yes pandoc",

      // Google Chrome: prints every PDF made from a page (FerrumPdf). Without it those downloads are a 500.
      // Google's package, not Ubuntu's chromium (a snap). Servers already running: cap <env> chrome:install
      "echo INSTALLING- Google Chrome",
      "wget -q -O /tmp/google-chrome-stable.deb https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb",
      "sudo apt-get install --yes /tmp/google-chrome-stable.deb",
      "rm -f /tmp/google-chrome-stable.deb",
      "google-chrome --version",

      // RVM
      "echo INSTALLING- RVM and Ruby 4.0.10",
      // rustc must be present when rvm compiles Ruby, or Ruby is built without YJIT
      // (config.yjit then silently does nothing; config/initializers/yjit_check.rb warns)
      "sudo apt-get install -y curl gnupg build-essential rustc",
      // jemalloc: preloaded by the puma/sidekiq units (LD_PRELOAD) to cut malloc fragmentation
      "sudo apt-get install -y libjemalloc2",
      "gpg --keyserver keyserver.ubuntu.com --recv-keys 409B6B1796C275462A1703113804BB82D39DC0E3 7D2BAF1CF37B13E2069D6956105BD0E739499BDB",
      // "curl -sSL https://get.rvm.io | bash",
      // "curl -sSL https://get.rvm.io | bash -s stable --rails"
      // intalling ruby along with rvm as rvm is not recognized as a package unless the terminal is reopened
      "curl -sSL https://get.rvm.io | bash -s stable --ruby=4.0.10",


      // docker
      "echo INSTALLING- Docker",
      "sudo apt install --yes apt-transport-https ca-certificates curl software-properties-common",
      "curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /usr/share/keyrings/docker-archive-keyring.gpg",
      "echo \"deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/docker-archive-keyring.gpg] https://download.docker.com/linux/ubuntu $(lsb_release -cs) stable\" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null",
      "sudo apt update",
      "sudo apt install --yes docker-ce",

      // database
      "echo INSTALLING- MySql",
      "sudo apt install --yes mysql-client",
      "sudo apt-get install --yes libmysqlclient-dev",
      // "sudo systemctl start mysql.service",
      // libreoffice
      // Pinned official TDF build in /opt, not the PPA: the PPA moves to whatever is newest, and
      // prod must run the version we tested. 24.2.7.2 (the March 2026 pin) hangs forever on some
      // merged documents (commitment template 126711, Dec 2026); 26.2.7.3 converts them in seconds.
      // Prod IN and US app boxes run exactly this since 2026-12-10. To change the version, change it here
      // AND on the running boxes, which keep older builds in /opt for rollback via the symlink.
      "echo INSTALLING- LibreOffice 26.2.7.3",
      // Runtime libraries the TDF build links against (the PPA package used to pull these in).
      // Jammy (22.04) package names, matching source_ami_filter above; 24.04 renames two of them
      // (libcups2t64, libglib2.0-0t64).
      "sudo apt-get install --yes --no-install-recommends libxml2 libxslt1.1 libnss3 libcairo2 libcups2 libdbus-1-3 libx11-6 libx11-xcb1 libxext6 libxrender1 libxinerama1 libsm6 libice6 libglib2.0-0 fontconfig libfreetype6",
      "cd /tmp && wget -q https://downloadarchive.documentfoundation.org/libreoffice/old/26.2.7.3/deb/x86_64/LibreOffice_26.2.7.3_Linux_x86-64_deb.tar.gz",
      "cd /tmp && tar -xzf LibreOffice_26.2.7.3_Linux_x86-64_deb.tar.gz",
      "sudo dpkg -i /tmp/LibreOffice_26.2.7.3_Linux_x86-64_deb/DEBS/*.deb || sudo apt-get -f install --yes",
      // The app runs `soffice` from PATH; /usr/local/bin comes before /usr/bin
      "sudo ln -sfn /opt/libreoffice26.2/program/soffice /usr/local/bin/soffice",
      "soffice --version",
      "rm -rf /tmp/LibreOffice_26.2.7.3_Linux_x86-64_deb /tmp/LibreOffice_26.2.7.3_Linux_x86-64_deb.tar.gz",
      // No monit: puma and sidekiq are supervised by their systemd units
      // (installed by cap IRM:setup / deploy). monit running alongside them
      // could launch duplicate copies — see monit:retire in config/deploy.rb.
      // log rotate
      "sudo apt install --yes logrotate",
      // nginx
      "echo INSTALLING- Nginx",
      "sudo apt install --yes nginx",
      "sudo ufw app list",
      "sudo ufw allow 'Nginx HTTP'",
      "sudo ufw status",
      "systemctl status nginx",
      // pdftk
      "echo INSTALLING- pdftk",
      "sudo apt install --yes pdftk",
      "sudo apt install --yes pv",
      "sudo apt install --yes unzip",
      "sudo apt install --yes imagemagick",
      "sudo apt install --yes poppler-utils",
      "sudo apt install --yes ffmpeg",
      "sudo apt install --yes pandoc",

      // node_exporter — installed natively (systemd), NOT via Docker. A Dockerized
      // node-exporter only ever sees its own container's mount namespace (Docker always
      // injects just /etc/hostname, /etc/hosts, /etc/resolv.conf as bind-mounts), so disk/inode
      // metrics silently report nothing for the host. Baking it in natively here means every
      // app server built from this AMI has correct CPU/memory/disk/network visibility from boot.
      "echo INSTALLING- node_exporter",
      "sudo useradd --no-create-home --shell /usr/sbin/nologin node_exporter || true",
      "curl -sL https://github.com/prometheus/node_exporter/releases/download/v1.8.2/node_exporter-1.8.2.linux-amd64.tar.gz -o /tmp/node_exporter.tar.gz",
      "tar xzf /tmp/node_exporter.tar.gz -C /tmp",
      "sudo cp /tmp/node_exporter-1.8.2.linux-amd64/node_exporter /usr/local/bin/node_exporter",
      "sudo chown node_exporter:node_exporter /usr/local/bin/node_exporter",
      "rm -rf /tmp/node_exporter.tar.gz /tmp/node_exporter-1.8.2.linux-amd64",
      "sudo tee /etc/systemd/system/node_exporter.service > /dev/null <<EOL",
      "[Unit]",
      "Description=Prometheus Node Exporter",
      "Wants=network-online.target",
      "After=network-online.target",
      "",
      "[Service]",
      "User=node_exporter",
      "Group=node_exporter",
      "Type=simple",
      "ExecStart=/usr/local/bin/node_exporter",
      "Restart=on-failure",
      "",
      "[Install]",
      "WantedBy=multi-user.target",
      "EOL",
      "sudo systemctl daemon-reload",
      "sudo systemctl enable node_exporter",
      "sudo systemctl start node_exporter",

    ]
  }

  # Copy over the ssh keys to the prod/dev server
  dynamic "provisioner" {
    for_each = jsondecode(var.ssh_keys_to_copy)
    labels = ["file"]
    content {
      source      = "${var.user_home_dir}/.ssh/${provisioner.value}"
      destination = "/home/ubuntu/.ssh/${provisioner.value}"
    }
  }

}
