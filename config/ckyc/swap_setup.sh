#!/usr/bin/env bash
# Gives a CKYC host a 1 GB swap file: a CKYC host is small (1-2 GB of RAM), and without swap a spike (an Ubuntu auto-update)
# can get tinyproxy killed. New hosts run it on first boot. Safe to run again, also on a live host:
#   ssh <ckyc-host> 'sudo bash -s' < config/ckyc/swap_setup.sh
set -euo pipefail

[ "$(id -u)" = 0 ] || { echo "Run with sudo" >&2; exit 1; }

if ! swapon --show=NAME --noheadings | grep -qx /swapfile; then
  rm -f /swapfile
  fallocate -l 1G /swapfile
  chmod 600 /swapfile
  mkswap -q /swapfile
  swapon /swapfile
fi
grep -q '^/swapfile ' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab

swapon --show
