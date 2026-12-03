# Lab: The Warehouse Migration (LVM end-to-end)

**Objective area:** XK0-006, storage: LVM (PV / VG / LV lifecycle)
**Time:** 60–90 min
**Needs:** any Linux VM with `lvm2` installed, run as root. No extra virtual disks needed: the lab uses loop-backed files under `/var/lib/lvmlab`.

## Story

You've inherited a server called **warehouse**. Its data lives on an aging disk (`DISK0`) and a small disk (`DISK1`). Over one maintenance window you must:

1. Build the storage.
2. Grow it twice, in two different ways.
3. Move the data off the failing disk while it stays mounted.
4. Retire the old disk.
5. Ship the disks to "another server" and bring the VG back up there.
6. Decommission everything.

Through all of it, the warehouse data must survive. A checksum proves it.

## Scripts

| Script | What it does |
|---|---|
| `setup.sh` | Creates 3 loop disks: DISK0 512 MiB, DISK1 256 MiB, DISK2 768 MiB. Writes their names to `/var/lib/lvmlab/loops.env`. |
| `move-disks.sh` | Detaches and reattaches the loop disks in a different order (simulates moving the disks to another server). |
| `verify.sh` | Checkpoint after Phase 6. Use `verify.sh --final` after Phase 7. |
| `rollback.sh` | Returns the VM to its pre-lab state from **any** point, including a half-done `pvmove` or an exported VG. |

```bash
sudo ./setup.sh
sudo -i
source /var/lib/lvmlab/loops.env      # gives you $DISK0 $DISK1 $DISK2
```

## Command checklist

Tick each one off as you use it. Every command appears in at least one task.

`pvcreate` `pvdisplay` `pvs` `pvscan` `pvresize` `pvmove` `pvremove`
`vgcreate` `vgdisplay` `vgs` `vgscan` `vgextend` `vgchange` `vgexport` `vgimport` `vgremove`
`lvcreate` `lvdisplay` `lvs` `lvextend` `lvresize` `lvchange` `lvremove`
Bonus, not on your list but needed: `vgreduce`

---

## Phase 0: Recon

**T0.1:** Before touching anything, survey what LVM currently sees on the box. Use **`pvscan`**, **`vgscan`**, **`pvs`**, **`vgs`**, **`lvs`**.
*Question:* what is the difference between what `pvscan` reports and what `pvs` reports?

## Phase 1: Build

**T1.1:** Initialize `$DISK0` and `$DISK1` as physical volumes (**`pvcreate`**). Inspect one with **`pvdisplay`** and note its `PV UUID`. You'll want that UUID in Phase 5.

**T1.2:** Create volume group `vg_lab` from both PVs with an extent size of **8 MiB** (**`vgcreate`**). Confirm it with **`vgdisplay`**: record `PE Size`, `Total PE` and `Free PE`.
*Question:* why is `Total PE` slightly less than 768 MiB / 8 MiB?

**T1.3:** Create two LVs (**`lvcreate`**):
- `lv_data`: 400 MiB
- `lv_logs`: 200 MiB

Put ext4 on both. Mount them on `/mnt/lab/data` and `/mnt/lab/logs`.

**T1.4:** Seed the warehouse data and record its checksum:
```bash
dd if=/dev/urandom of=/mnt/lab/data/inventory.bin bs=1M count=150
cd /mnt/lab/data && sha256sum inventory.bin > /var/lib/lvmlab/data.sha256
```

**T1.5:** Inspect `lv_data` with **`lvdisplay`**, then **`lvs`**. Find the device-mapper path for it and the `LV Path` symlink.

## Phase 2: Grow (way 1: more extents, same disks)

**T2.1:** Grow `lv_data` by **100 MiB**, filesystem included, in **one** command, while mounted (**`lvextend`**). Prove the filesystem grew with `df -h`.

**T2.2:** The logs LV was oversized. Shrink `lv_logs` to **150 MiB**, filesystem included (**`lvresize`**).
⚠️ ext4 can only shrink **unmounted**. Remount it afterwards.
*Question:* what would happen if `lv_logs` were XFS?

## Phase 3: Grow (way 2: the disk itself got bigger)

The SAN admin grew `DISK1` from 256 MiB to 512 MiB:
```bash
truncate -s 512M /var/lib/lvmlab/disk1.img
losetup -c $DISK1          # tell the kernel the loop device changed size
```

**T3.1:** Make LVM see the extra space (**`pvresize`**). Prove it with **`pvs`** (PFree) and **`vgs`** (VFree).

## Phase 4: Migrate off the failing disk (online)

`DISK0` is throwing SMART errors.

**T4.1:** Initialize `$DISK2`, then add it to `vg_lab` (**`pvcreate`**, **`vgextend`**).

**T4.2:** With `lv_data` **still mounted**, move every extent off `$DISK0` (**`pvmove`**). In a second terminal, while it runs, look at `lvs -a`.
*Question:* what is the temporary hidden LV you see, and why does it exist?

**T4.3:** Confirm `$DISK0` has 0 used extents. Remove it from the VG (**`vgreduce`**), then wipe its LVM label (**`pvremove`**). Confirm with **`pvscan`**.

## Phase 5: Ship the disks to another server

**T5.1:** Demonstrate LV-level control first (**`lvchange`**). Unmount `lv_logs` before you start.
- Make `lv_logs` read-only, mount it, and try to write to it. Explain what `mount` and the write tell you. Unmount it and set it back to read-write.
- Deactivate `lv_logs`, check its `lv_attr` in `lvs`, then reactivate it.

**T5.2:** Prepare the VG for transport: unmount both LVs, deactivate the whole VG (**`vgchange`**), then mark it exported (**`vgexport`**). Look at the attribute column in **`pvs`** and **`vgs`**.

**T5.3:** "Move" the disks:
```bash
/path/to/move-disks.sh
source /var/lib/lvmlab/loops.env
```
Your `/dev/loopN` names have changed.

**T5.4:** On the "new server": rescan (**`pvscan`**, **`vgscan`**), import the VG (**`vgimport`**), activate it (**`vgchange`**), remount both LVs, and verify the data:
```bash
cd /mnt/lab/data && sha256sum -c /var/lib/lvmlab/data.sha256
```
*Question:* the device names changed. How did LVM still assemble the right VG? (Hint: T1.1.)

### ✅ Checkpoint
```bash
./verify.sh
```

## Phase 6: Housekeeping

**T6.1:** Final inventory for the change ticket: **`pvs`**, **`vgs`**, **`lvs -o +devices`**. Which PV does each LV live on now?

## Phase 7: Decommission

**T7.1:** Unmount both LVs and remove them (**`lvremove`**).
**T7.2:** Remove the VG (**`vgremove`**).
**T7.3:** Wipe the remaining PV labels (**`pvremove`**).

```bash
./verify.sh --final
./rollback.sh          # back to baseline, ready for a replay
```

---

## Break-it variants (for replays)

Run these on later passes, then fix the problem without using `rollback.sh`:

- **B1:** In Phase 4, Ctrl-C the `pvmove` halfway through. Figure out how to resume it, and how to abort it instead.
- **B2:** In Phase 4, try `pvremove $DISK0` *before* `vgreduce`. Read the error.
- **B3:** In Phase 5, try `vgexport` while the LVs are still mounted. Read the error.
- **B4:** In Phase 2, run `lvresize -L 100M` instead of `-L +100M` on `lv_data` **without** `-r`, then try to mount it. (Don't keep the data. Run rollback after.) This is the most dangerous LVM typo there is.
- **B5:** Run `vgremove vg_lab` with LVs still mounted.

## Theory to chase in your books

- **Extents:** PE vs LE, why PE size matters (`vgcreate -s`), and how LE→PE mapping makes `pvmove` possible.
- **On-disk metadata:** the LVM2 label (sector 1), the metadata area, and the PV/VG UUIDs. This is why T5.4 works despite renamed devices.
- **`/etc/lvm/backup` and `/etc/lvm/archive`:** every change you made left a metadata snapshot. Look at them after the lab. Read up on `vgcfgrestore`.
- **device-mapper:** `dmsetup ls`, `dmsetup table`. LVM is a front-end that writes dm tables. Look at the table during the `pvmove` (dm-mirror).
- **Filesystem vs block device:** growing the LV ≠ growing the filesystem. ext4 grows online and shrinks offline; XFS grows online and **never shrinks**.
- **LVM devices file** (`/etc/lvm/devices/system.devices`, RHEL 9+): which devices LVM is even allowed to look at, and why `vgscan`/`pvscan` can miss disks that aren't listed.

## Exam traps

- `lvextend -L 500M` = **to** 500M. `lvextend -L +500M` = **by** 500M. The same applies to `lvresize`, where getting it wrong can shrink and destroy data.
- Without `-r` (`--resizefs`), the LV grows but the filesystem doesn't. `df` won't change.
- `lvextend -l +100%FREE` uses extents (`-l`), not size (`-L`).
- Order to retire a disk: `pvmove` → `vgreduce` → `pvremove`. `pvremove` refuses a PV that's still in a VG.
- `vgexport` requires the VG to be inactive (`vgchange -an`).
- `pvmove` needs free extents elsewhere in the **same VG**.
- `vgchange -ay` activates; `-an` deactivates. `lvchange` does the same for one LV.

---

## Solutions (try first!)

<details>
<summary>Phase 0–1</summary>

```bash
pvscan; vgscan; pvs; vgs; lvs
pvcreate $DISK0 $DISK1
pvdisplay $DISK0
vgcreate -s 8M vg_lab $DISK0 $DISK1
vgdisplay vg_lab
lvcreate -n lv_data -L 400M vg_lab
lvcreate -n lv_logs -L 200M vg_lab
mkfs.ext4 /dev/vg_lab/lv_data; mkfs.ext4 /dev/vg_lab/lv_logs
mount /dev/vg_lab/lv_data /mnt/lab/data; mount /dev/vg_lab/lv_logs /mnt/lab/logs
lvdisplay vg_lab/lv_data; lvs
ls -l /dev/vg_lab/ /dev/mapper/
```
Total PE is less than 96 because each PV reserves space at the start for the label and metadata area, and any partial extent at the end is unusable.
</details>

<details>
<summary>Phase 2–3</summary>

```bash
lvextend -r -L +100M vg_lab/lv_data
umount /mnt/lab/logs
lvresize -r -L 150M vg_lab/lv_logs     # rounds to 152M with 8M extents
mount /dev/vg_lab/lv_logs /mnt/lab/logs
truncate -s 512M /var/lib/lvmlab/disk1.img; losetup -c $DISK1
pvresize $DISK1; pvs; vgs
```
XFS: the shrink fails. XFS cannot be shrunk; you'd back up, recreate smaller, and restore.
</details>

<details>
<summary>Phase 4</summary>

```bash
pvcreate $DISK2
vgextend vg_lab $DISK2
pvmove $DISK0              # other terminal: lvs -a  → [pvmove0]
pvs                        # DISK0 PFree == PSize
vgreduce vg_lab $DISK0
pvremove $DISK0
pvscan
```
`pvmove0` is a temporary mirror: the extents are mirrored to the new PV, then the mapping is switched. That's why it works online.
B1: run `pvmove` with no arguments to resume, or `pvmove --abort` to abort.
</details>

<details>
<summary>Phase 5–7</summary>

```bash
umount /mnt/lab/logs
lvchange -p r vg_lab/lv_logs
mount /dev/vg_lab/lv_logs /mnt/lab/logs   # "write-protected, mounting read-only"
touch /mnt/lab/logs/x                     # Read-only file system
umount /mnt/lab/logs
lvchange -p rw vg_lab/lv_logs
lvchange -an vg_lab/lv_logs; lvs; lvchange -ay vg_lab/lv_logs
umount /mnt/lab/data
vgchange -an vg_lab
vgexport vg_lab
pvs; vgs                          # 'x' in attr = exported
./move-disks.sh; source /var/lib/lvmlab/loops.env
pvscan; vgscan
vgimport vg_lab
vgchange -ay vg_lab
mount /dev/vg_lab/lv_data /mnt/lab/data; mount /dev/vg_lab/lv_logs /mnt/lab/logs
cd /mnt/lab/data && sha256sum -c /var/lib/lvmlab/data.sha256
./verify.sh
pvs; vgs; lvs -o +devices
umount /mnt/lab/data /mnt/lab/logs
lvremove vg_lab/lv_data vg_lab/lv_logs
vgremove vg_lab
pvremove $DISK1 $DISK2
./verify.sh --final
```
LVM finds PVs by the UUID in their on-disk label, not by `/dev` name.
</details>
