#!/usr/bin/env bash
# LVM Warehouse Migration lab: verify
#   verify.sh          checkpoint after Phase 6 (before decommission)
#   verify.sh --final  after Phase 7 (everything torn down)
set -uo pipefail

LAB=/var/lib/lvmlab
ENV=$LAB/loops.env
pass=0; fail=0
ok()  { echo "  [PASS] $1"; pass=$((pass+1)); }
bad() { echo "  [FAIL] $1"; fail=$((fail+1)); }
chk() { if eval "$2" &>/dev/null; then ok "$1"; else bad "$1"; fi; }

[[ $EUID -eq 0 ]] || { echo "Run as root."; exit 1; }
[[ -f $ENV ]] || { echo "Lab is not set up."; exit 1; }
# shellcheck disable=SC1090
source "$ENV"

mib() { "$@" --noheadings --units m --nosuffix 2>/dev/null | tr -d ' ' | cut -d. -f1; }

if [[ "${1:-}" == "--final" ]]; then
  echo "Final check: decommission"
  chk "vg_lab no longer exists"        "! vgs vg_lab"
  chk "DISK0 is not a PV"              "! pvs $DISK0"
  chk "DISK1 is not a PV"              "! pvs $DISK1"
  chk "DISK2 is not a PV"              "! pvs $DISK2"
  chk "nothing mounted under /mnt/lab" "! findmnt -rn /mnt/lab/data"
else
  echo "Checkpoint: after Phase 6"
  chk "vg_lab exists"                         "vgs vg_lab"
  chk "vg_lab is not exported"                "! vgs --noheadings -o vg_attr vg_lab | grep -q '^..x'"
  chk "vg_lab has exactly 2 PVs"              "[[ \$(vgs --noheadings -o pv_count vg_lab | tr -d ' ') == 2 ]]"
  chk "DISK0 has been removed from LVM"       "! pvs $DISK0"
  chk "DISK1 belongs to vg_lab"               "[[ \$(pvs --noheadings -o vg_name $DISK1 | tr -d ' ') == vg_lab ]]"
  chk "DISK2 belongs to vg_lab"               "[[ \$(pvs --noheadings -o vg_name $DISK2 | tr -d ' ') == vg_lab ]]"
  chk "DISK1 PV was resized to ~512 MiB"      "[[ \$(mib pvs -o pv_size $DISK1) -ge 500 ]]"
  chk "lv_data is at least 500 MiB"           "[[ \$(mib lvs -o lv_size vg_lab/lv_data) -ge 500 ]]"
  chk "lv_logs is 152 MiB or smaller"         "[[ \$(mib lvs -o lv_size vg_lab/lv_logs) -le 152 ]]"
  chk "lv_data is active and read-write"      "lvs --noheadings -o lv_attr vg_lab/lv_data | grep -q '^ *-wi-a'"
  chk "lv_data filesystem fills the LV"       "[[ \$(df -BM --output=size /mnt/lab/data | tail -1 | tr -dc 0-9) -ge 450 ]]"
  chk "lv_data mounted on /mnt/lab/data"      "findmnt -rn /mnt/lab/data"
  chk "warehouse data survived (sha256)"      "cd /mnt/lab/data && sha256sum -c --status $LAB/data.sha256"
fi

echo
echo "Result: $pass passed, $fail failed"
[[ $fail -eq 0 ]]
