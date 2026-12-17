#!/bin/bash
# Only for hosts that ran Digio's CKYC service (Docker + a data disk at /opt/ckyc). New hosts don't run this:
# direct CKYC and KRA need only tinyproxy (tinyproxy_setup.sh). IRM-Infra's ckyc/host_setup.sh, plus Digio's images.
# Safe to run again on a live host:  ssh -J ubuntu@$APP ubuntu@$CKYC 'sudo bash -s' < config/ckyc/host_setup.sh
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

apt-get update -y
apt-get install -y docker.io docker-compose-v2 postgresql-client unzip zip jq curl openssl
# Ubuntu 24.04 has no awscli package: the AWS CLI comes as a snap (provision_fund.sh reads SSM with it)
command -v aws >/dev/null || snap install aws-cli --classic
usermod -aG docker ubuntu
systemctl enable --now docker

# The data volume holds every fund's Postgres data and deployment folder. It is the only whole disk
# with no partitions and nothing mounted (the root disk has partitions); device names vary on Nitro.
DEV=""
for disk in $(lsblk -dpno NAME,TYPE | awk '$2 == "disk" {print $1}'); do
  [ "$(lsblk -no NAME "$disk" | wc -l)" -gt 1 ] && continue
  [ -n "$(lsblk -no MOUNTPOINT "$disk" | tr -d '[:space:]')" ] && continue
  DEV=$disk
done
if [ -n "$DEV" ] && ! blkid "$DEV" >/dev/null 2>&1; then mkfs.ext4 -L ckyc-data "$DEV"; fi

mkdir -p /opt/ckyc
grep -q ckyc-data /etc/fstab || echo 'LABEL=ckyc-data /opt/ckyc ext4 defaults,nofail 0 2' >> /etc/fstab
mount -a
chown ubuntu:ubuntu /opt/ckyc
echo "CKYC host ready: $(df -h /opt/ckyc | tail -1)"

# Digio's images, pinned (docs/operations/ckyc_1_3_setup.md, 4.1). Never :latest
docker pull digiotech/digio-ckyc:digio_ckyc_v4.1.3.014
docker pull digiotech/digio-ckyc-ui:amd_v1.1.7
echo "CKYC images pulled"
