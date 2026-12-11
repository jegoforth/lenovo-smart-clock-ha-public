# 15 — AVB unlock, slot A root attempt, and why boot_a-debug-v2 hangs

**Date:** 2026-12-10 / 11. Steps 1–3 were done in an earlier session and are recorded here from the
handoff; step 4 onward is offline analysis on the PC (no device writes).

## What happened (from the handoff)
1. AVB ("at-vboot") unlock done with the method and files from the XDA thread
   [Lenovo Smart Clock (Bootloader/AVB unlock, Firmware, Region Changer, Kernel Source)](https://xdaforums.com/t/lenovo-smart-clock-bootloader-avb-unlock-firmware-region-changer-kernel-source.4130295/).
   This repo does not include those files; follow the thread for this step. Succeeded ~2026-12-10 late evening.
   `getvar at-vboot-state` → `avb-locked: 0`. **Permanent.**
2. Flashed `system_a-root-v1.bin` to slot A → hung on Google dots, no adb/Wi-Fi.
3. Flashed `boot_a-debug-v2.bin` (cmdline fix + serial logging + permissive) → screen dark, no boot.
   As of 2026-12-11 01:25 UTC the clock is dark and sitting in fastboot (Device Manager shows
   "Android Bootloader Interface").

## Re-verification of boot_a-debug-v2.bin (offline)
| image | sha256 | kernel | ramdisk | cmdline |
|---|---|---|---|---|
| `boot_a.bin` (stock) | `d86df603…374d` | `6d2ad661…` 7,731,332 B | `2a2acdf7…` 5,089,620 B | `bootopt=64S3,32N2,64N2 buildvariant=user` |
| `boot_a-root-v1.bin` | `c8f1f843…c024` | same | `42123f02…` 5,089,621 B | same as stock |
| `boot_a-debug-v2.bin` | `93b189e6…2686` | same | same as root-v1 | see below |

- Header v0, page 2048, addresses unchanged; SHA1 id field valid; kernel byte-identical to stock.
- Images are trimmed to 12,826,624 B (end of payload); AVB footer dropped (fine, AVB is off).
- v2 cmdline (202 B):
  `… skip_initramfs rootwait ro init=/init root=PARTLABEL=system_a androidboot.slot_suffix=_a androidboot.selinux=permissive console=ttyMT0,921600n8 printk.devkmsg=on`

### Bug found: `root=PARTLABEL=` is not supported by this kernel
The kernel is **Linux 4.4.95+** (`android-build`, 2020-12-13). Its `name_to_dev_t()` only knows
`/dev/…`, `major:minor`, and `PARTUUID=` — the string `PARTLABEL` does not appear anywhere in the
decompressed kernel (`PARTUUID=`, `Waiting for root device %s...` and the `dm=` early-mapper do).
`PARTLABEL=` support for `root=` only arrived in much newer kernels.

With `rootwait`, an unparseable `root=` makes `prepare_namespace()` loop forever printing
"Waiting for root device PARTLABEL=system_a...". That is a silent, dark-screen hang — exactly what
was seen. (If LK appends its own `root=` *after* ours, the later one wins and this would be
harmless; but without UART we can't see the final cmdline, so the bad value has to go either way.)

## Fix built: boot_a-debug-v3.bin (not flashed)
GPT (`gpt.bin` backup): `system_a` = **p17**, PARTUUID **`9f30c820-f5bc-4c3e-a61d-5adc483114a3`**
(boot_a p15, vbmeta_a p19, vendor_a p21).

- `root=PARTLABEL=system_a` → `root=PARTUUID=9f30c820-f5bc-4c3e-a61d-5adc483114a3` (229 B cmdline).
- Only header bytes 0x98–0x124 differ from v2 (126 bytes, all inside the cmdline field). Kernel,
  ramdisk, SHA1 id unchanged.
- SHA256 `126c61008a5702d69038060ed6ee64d26f5966e12d82e1c0c0730053b7ff587d`, 12,826,624 B,
  in `lenovo-smart-clock-backup\boot_a-debug-v3.bin`.

### Proposed device write (needs Eric's OK)
```
fastboot flash boot_a boot_a-debug-v3.bin
fastboot set_active a
fastboot reboot
```
Undo: re-flash `boot_a.bin` (stock) the same way; recovery path via `set_active a` +
`reboot-bootloader` unchanged.

### What could still stop it (next stage after the root mount)
- `fstab.mt8167` mounts `vendor`/`oem` with the `avb` flag. If LK no longer passes the
  `androidboot.vbmeta.*` properties after the AVB unlock, fs_mgr may refuse to mount vendor and
  init will stop there. That would show as dots, not a dark screen — progress, and the UART
  console (adapter arrives Sat 2026-12-12) is the right tool to confirm it.

## Flash of debug-v3 (2026-12-11 ~01:28 UTC, Eric approved in thread)
- Pre-checks: v3 SHA256 matched; one device `<serial>`; current-slot `a`; `avb-locked: 0`,
  `bootloader-locked: 1` (Android Things lock flag; v2 also flashed fine with it set).
- `fastboot flash boot_a boot_a-debug-v3.bin` → OKAY (12,526 KB; the "super" probe error is harmless).
- `fastboot set_active a` → OKAY; `fastboot reboot` → OKAY.
- ~3 min later: `adb devices` empty; clock is **back in fastboot** (different from v2's dark hang).
- Clock was on wall power throughout (USB does not power it), so power is not the cause.
- Read-only getvar afterwards: `slot-retry-count:a 0`, `slot-unbootable:a yes`, `slot-successful:a no`.

### Interpretation
v2 hung forever in the kernel (`rootwait` on an unparseable root), which never burns retries.
v3 burned all of slot A's retries, so each attempt **booted and then rebooted**: the kernel got past
the root mount and something later reset it. On Android 8.1 a fatal `init` error reboots into the
bootloader, which fits. Most likely suspects, in order:
1. fstab mounts `/` , `/vendor`, `/oem` with the `avb` flag. With AVB unlocked, LK probably no longer
   passes `androidboot.vbmeta.*`, so fs_mgr's AVB setup fails and init aborts.
2. Something in the `system_a-root-v1` modifications (sepolicy/props) failing in init.
Not a signature refusal: the image was accepted and retries were consumed.
