# 07 — Flash patched boot_b and ADB test

**Date:** 2026-12-09, ~15:34 ET. Approved by Eric ("flash and test"). Only `boot_b` was written.

## Flash
Written over mtkclient BROM (Vol+ replug), `boot_b` partition only:
```
python mtk.py w boot_b ..\lenovo-smart-clock-backup\boot_b-magisk.img --noreconnect
```
Result (log [`logs/08-flash-bootb.txt`](../logs/08-flash-bootb.txt)):
```
Progress: 100.0% Write: (0x2000000/0x2000000)
Wrote boot_b-magisk.img to sector 199720 with sector count 65536.
```
65536 sectors × 512 = 33,554,432 B = the whole partition. No other partition, slot, or vbmeta touched.

## Boot result
Eric power-cycled (power adapter, no buttons). The clock **booted fully and normally** to the stock
"Link account" screen, name "Office clock". **No bootloop, nothing broken.** But:

- `adb devices -l` → empty, for 6+ minutes.
- No new USB device of any kind appeared in Device Manager (no `VID_18D1` ADB gadget, no unknown
  device). So the USB gadget never switched to ADB — adbd/our overlay never ran on this boot.

## Why: Android 8.1 is pre-2SI, so the boot ramdisk only runs in recovery

> **CORRECTION (see [10-recovery-adb.md](10-recovery-adb.md)):** the clock later turned out to have
> **fallen back to stock slot A** (slot B marked unbootable). So this "booted fine, no ADB" test
> most likely showed **stock slot A**, not our modified slot B. The pre-2SI reasoning below is
> **unconfirmed** by this test; treat it as a hypothesis, not a result.
The Magisk method works on the Xiaomi X04G because that clock is **Android 10**, which uses
**two-stage init (2SI)**: the boot image's ramdisk runs `magiskinit` on *every* boot, so the ADB
overlay fires on a normal boot.

This Lenovo clock is **Android Things 8.1, SDK 27** — *before* 2SI (introduced in Android 9/SDK 28):
- `ro.build.version.sdk=27`, `ro.build.system_root_image=true`, `ro.build.ab_update=true`.
- On this model, a **normal boot** has the bootloader mount `/system` as root directly
  (`skip_initramfs`) and run `/system/bin/init`; the **boot partition's ramdisk is used only in
  recovery mode** (it *is* the recovery ramdisk — `sbin/recovery`, `system.symlink → /system_root/system`).

So patching the boot ramdisk roots **recovery**, not the normal OS. That's why the device booted
perfectly stock: on a normal boot the patched ramdisk is simply never executed. **The patched image
is harmless** — it changes nothing about the normal boot path.

## Current state
- Clock: working, stock UI, unlocked. `boot_b` currently holds `boot_b-magisk.img` (benign).
- Nothing lost; the account-link prompt is the earlier unlock reset, not this flash.

## Options for getting a shell / driver data (awaiting Eric)

**A. Mine the backup images offline (recommended, zero device risk).**
We already dumped `system_b` (512 MB), `vendor_b` (64 MB), `oem_b` (500 MB) — all ext4. On the PC we
can read every `/vendor/lib*/hw` HAL, kernel modules, the TAS5782M/audio config, display, wifi
firmware and `build.prop`, which is exactly the data the Linux port needs. No reboot, no risk.

**B. Recovery ADB test (small reboot, low risk).**
Because the patched ramdisk *is* the recovery ramdisk, booting to **recovery** may bring up
unauthenticated ADB (`fastboot oem reboot-recovery` — the LK advertises that verb). That gives a live
recovery shell (ramdisk only; `/system` and `/vendor` can be mounted read-only from there). Undo =
reboot. Uncertain whether Magisk's overlay fires in recovery, so this is a quick experiment.

**C. Persistent Android root (most invasive, not recommended now).**
Would require disabling AVB/dm-verity (`fastboot --disable-verity --disable-verification` on vbmeta)
and modifying `system_b` to auto-enable adb. Writes system + vbmeta; higher risk; only worth it if we
want a rooted *Android* long-term, which the Linux goal makes unnecessary.

## Undo (stock boot), whenever wanted
```
python mtk.py w boot_b ..\lenovo-smart-clock-backup\boot_b.bin --noreconnect
```
(Re-lock later: `w seccfg seccfg.bin`.) Leaving `boot_b-magisk.img` in place is fine and keeps the
recovery-ADB experiment (option B) available.
