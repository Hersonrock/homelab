#!/usr/bin/env bash
# LVM Warehouse Migration lab: simulate unplugging the disks and plugging
# them into "another server". Detaches every lab loop device and reattaches
# them in reverse order, so they come back with different /dev/loopN names.
set -euo pipefail

LAB=/var/lib/lvmlab
ENV=$LAB/loops.env

[[ $EUID -eq 0 ]] || { echo "Run as root."; exit 1; }
[[ -f $ENV ]] || { echo "Lab is not set up."; exit 1; }

if lvs --noheadings -o lv_active vg_lab 2>/dev/null | grep -q active; then
  echo "vg_lab still has active LVs. You can't pull disks out from under a live VG."
  exit 1
fi

# shellcheck disable=SC1090
source "$ENV"
echo "Before: DISK0=$DISK0 DISK1=$DISK1 DISK2=$DISK2"

for img in disk0 disk1 disk2; do
  for dev in $(losetup -j "$LAB/$img.img" -O NAME -n); do losetup -d "$dev"; done
done

# Reattach in reverse order so DISK0 and DISK2 swap /dev/loopN names
{
  echo "DISK2=$(losetup -f --show "$LAB/disk2.img")"
  echo "DISK1=$(losetup -f --show "$LAB/disk1.img")"
  echo "DISK0=$(losetup -f --show "$LAB/disk0.img")"
} > "$ENV"

# shellcheck disable=SC1090
source "$ENV"
echo "After:  DISK0=$DISK0 DISK1=$DISK1 DISK2=$DISK2"
echo
echo "Disks moved. Re-run:  source $ENV"
