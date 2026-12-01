#!/usr/bin/env bash
# LVM Warehouse Migration lab: rollback
# Returns the VM to its pre-lab state from ANY point in the lab,
# including a half-finished pvmove or an exported VG.
set -uo pipefail

LAB=/var/lib/lvmlab
ENV=$LAB/loops.env

[[ $EUID -eq 0 ]] || { echo "Run as root."; exit 1; }

umount /mnt/lab/data /mnt/lab/logs 2>/dev/null
pvmove --abort 2>/dev/null
vgimport vg_lab 2>/dev/null
vgchange -an vg_lab 2>/dev/null
vgremove -ff -y vg_lab 2>/dev/null

for img in disk0 disk1 disk2; do
  [[ -f "$LAB/$img.img" ]] || continue
  for dev in $(losetup -j "$LAB/$img.img" -O NAME -n); do
    pvremove -ff -y "$dev" 2>/dev/null
    command -v lvmdevices >/dev/null && lvmdevices -y --deldev "$dev" 2>/dev/null
    losetup -d "$dev"
  done
done

rm -rf "$LAB"
rmdir /mnt/lab/data /mnt/lab/logs /mnt/lab 2>/dev/null

echo "Rollback complete. Run setup.sh to start again."
