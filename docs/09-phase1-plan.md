# 09 — Phase 1 plan: first Linux-side shell on the hardware

**Date:** 2026-12-09. **PC-only so far. No device write or boot happens without Eric's explicit OK.**
Goal of Phase 1: get a **root shell running on the clock's own kernel over the existing USB-A cable**,
so we can probe display, audio, mics, touch and Wi-Fi on real hardware before building a rootfs.

## The boot mechanics we have to work with
- Android boot image **v0**, page 2048. Stock kernel = **32-bit ARM** (`armeabi-v7a`), gzip, with the
  DTB appended. The LK bootloader has **no `fastboot boot`**, so any boot image must be **flashed**.
- This is Android 8.1 **system-as-root, pre-2SI**: on a **normal** boot the LK appends `skip_initramfs`
  and mounts `/system` as root — the boot partition's ramdisk is **ignored**. The ramdisk runs **only
  when booting to recovery** (LK strings confirm a separate recovery load path and a
  `reboot-recovery` path). This is exactly why the Magisk image booted stock with no effect.
- **We turn that to our advantage:** a modified boot image still boots **stock Android normally**
  (ramdisk ignored), and our custom environment runs **only when we ask for recovery**. So the test
  image is inherently low-risk — a normal power-on is unchanged.

## Chosen approach: recovery ramdisk with unauthenticated ADB
The stock recovery binaries are all **statically linked 32-bit ARM** (`init`, `adbd`, `recovery`), and
`usb_f_fs` (functionfs), `libcomposite` and `configfs` are **built into the kernel**. So the simplest,
most reliable console is the one stock recovery already implements: **adbd over USB functionfs**. We
just enable it.

**Built (PC only, not flashed):** `lenovo-smart-clock-backup\boot_b-recovery-adb.img`
- **SHA256:** `e0eda031f8848fae067e6d9bdcc08ad5790fa1ec9bf363702553dd939cf20184` (33,554,432 B)
- Made with `magiskboot` from stock `boot_b.bin`: **kernel and DTB untouched**; the only change is the
  recovery ramdisk's `prop.default` → `ro.secure=0`, `ro.adb.secure=0`, `ro.debuggable=1`. The stock
  recovery `init.rc` already has `on property:ro.debuggable=1 … start adbd` and sets up the functionfs
  ADB gadget (`idVendor 18D1 / idProduct D001`), so this yields an **unauthenticated root adb shell in
  recovery**. (This is the deterministic version of option B in [07](07-root-flash.md); it does not
  rely on Magisk firing in recovery.)
- The `.img` is gitignored; its hash is recorded in the backup `SHA256SUMS.txt`.

## Exactly what gets written, and the undo
- **Write:** `boot_b` only, with `boot_b-recovery-adb.img`. Nothing else — no `system`, `vbmeta`,
  other slot, `misc`/`para`, or `userdata`.
- **Normal power-on afterward:** still boots **stock Android** (ramdisk ignored). The clock keeps
  working as today.
- **Undo (any time):** flash the stock image back —
  `python mtk.py w boot_b ..\lenovo-smart-clock-backup\boot_b.bin --noreconnect` (Vol+ BROM). Verified
  copies on C:, D:, USB E:.

## Slot strategy — recommendation
Keep it on **boot_b (active), enter via recovery.** We evaluated using `boot_a`/slot-switching to keep
slot b pristine and **recommend against it:** recovery lives *inside* the boot image (no separate
recovery partition), so a boot partition must be written regardless; switching the active slot to `a`
would boot the **older** slot-a system on a normal boot and requires writing `misc`/`para` (bootctrl)
— more moving parts, more risk, no upside. Writing `boot_b` while leaving normal boot = stock is the
smallest, most reversible change.

## Proposed first test (one write, awaiting OK)
1. Arm mtkclient, Eric does a Vol+ **BROM** replug:
   `python mtk.py w boot_b ..\lenovo-smart-clock-backup\boot_b-recovery-adb.img --noreconnect`
2. Boot to **recovery**: from the clock in fastboot (Vol+ power-on), `fastboot oem reboot-recovery`
   (fallback: the MT65xx recovery key combo). On the PC, `adb devices` should show the clock and give a
   **root shell** (`adb shell`, `adb root`).
3. **Read-only probes** from the shell, saved to the PC via `adb pull`:
   - `cat /proc/version`, `cat /proc/cmdline`, `dmesg`, `lsmod`, `cat /proc/iomem`
   - Display: `ls -l /dev/graphics/fb0 /sys/class/graphics/fb0/*`, read `virtual_size`/`bits_per_pixel`;
     optional visible test: write a pattern to `/dev/graphics/fb0` (reversible, just pixels).
   - Audio: `ls /dev/snd`, `cat /proc/asound/cards`; later `tinymix`/`tinyplay` with libs from a
     read-only mount of `system_b`.
   - Touch: `getevent -lp` (push a `toybox`/`busybox` armhf binary over adb if needed).
   - Wi-Fi (later probe): `insmod` the MT7668 `wlan_drv_gen4_mt7668.ko` with firmware from a read-only
     `vendor` mount; check `dmesg` and `ip link`.
4. Reboot to normal (stock Android) when done. If anything is wrong, restore stock `boot_b`.

Nothing in step 3 writes to the device’s storage; it reads a live system and pulls logs to the PC.

## After the shell works (Phase 1b / 2 preview)
- Confirm each driver loads on the stock kernel (above). This decides kernel route (reuse stock 4.4 vs
  mainline MT8167, per [08](08-firmware-analysis.md)).
- Then build an **armhf** rootfs (Alpine) and a real init that brings up the framebuffer UI, ALSA
  (TAS5782M + AFE DMIC per `mixer_paths_0.xml`) and MT7668 Wi-Fi, and run TECHO5's `echod`. That step
  will put a rootfs on `userdata` and gets its **own** approval.

## Optional backup console: UART
The DTB already sets `console=ttyS0,921600n1`, so the kernel prints to **UART** on the main-PCB pads
(TP30 = TX, TP29 = RX, **1.8 V logic**) with zero setup — the most robust bring-up console if USB/adb
ever fails. It needs a **1.8 V** USB-TTL adapter (a 3.3 V one can damage the pads) and tapping the
pads. Not required for the adb test above; worth having for later kernel work.

## What I need from Eric
- **OK to flash `boot_b-recovery-adb.img` and boot to recovery for the adb test** (one `boot_b` write;
  normal boot stays stock; undo = flash stock `boot_b`).
- Optional: whether he has a **1.8 V USB-TTL/UART adapter** (changes nothing now; helps later).
