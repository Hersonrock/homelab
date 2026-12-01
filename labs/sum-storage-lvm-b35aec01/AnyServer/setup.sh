#!/usr/bin/env bash
# LVM Warehouse Migration lab: setup
# Creates three loop-backed "disks" so the lab needs no extra virtual disks
# and leaves your VM's real storage alone.
set -euo pipefail

LAB=/var/lib/lvmlab
ENV=$LAB/loops.env

[[ $EUID -eq 0 ]] || { echo "Run as root."; exit 1; }
command -v pvcreate >/dev/null || { echo "lvm2 is not installed (dnf/apt install lvm2)."; exit 1; }
[[ -f $ENV ]] && { echo "Lab is already set up. Run rollback.sh first."; exit 1; }
vgs vg_lab &>/dev/null && { echo "A VG named vg_lab already exists. Run rollback.sh first."; exit 1; }

mkdir -p "$LAB" /mnt/lab/data /mnt/lab/logs

# disk0: old disk that will be decommissioned
# disk1: small disk whose backing store gets grown later (pvresize)
# disk2: new, bigger disk that receives the pvmove
truncate -s 512M "$LAB/disk0.img"
truncate -s 256M "$LAB/disk1.img"
truncate -s 768M "$LAB/disk2.img"

{
  echo "DISK0=$(losetup -f --show "$LAB/disk0.img")"
  echo "DISK1=$(losetup -f --show "$LAB/disk1.img")"
  echo "DISK2=$(losetup -f --show "$LAB/disk2.img")"
} > "$ENV"

echo "Lab disks ready:"
cat "$ENV"
echo
echo "Load them into your shell with:  source $ENV"
