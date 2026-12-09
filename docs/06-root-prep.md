# 06 — Root prep (Magisk on stock boot) — PC-side only

**Date:** 2026-12-09. Route chosen by Eric: root stock first, then plan Linux.
**Nothing in this step was written to or booted on the clock.** All work is on Dev PC against the
backup images. A device test sequence is proposed at the end and waits for Eric's explicit OK.

## boot_a / boot_b analysis
Both slots are Android boot image **header v0**, page size 2048, from Android Things 8.1.

| | boot_b (current slot) | boot_a |
|---|---|---|
| Linux | `4.4.95+` built **2021-10-05** | `4.4.95+` built 2020-12-13 |
| Android build | `OIMK.211005.001` (patch 2021-10) | patch 2021-01 |
| kernel | gzip, ARM 32-bit, DTB appended (0x10c0a bytes) | same |
| cmdline | `bootopt=64S3,32N2,64N2 buildvariant=user` | same |

Fingerprint: `Things/iot_mt8167s_som/mt8167s_som:8.1.0/OIMK.211005.001/7795499:user/release-keys`.
This is **Android Things** ("embedded" characteristics), A/B, **system-as-root**
(`ro.build.system_root_image=true`, `ro.build.ab_update=true`, `ro.treble.enabled=false`).

Because it's A/B system-as-root, the **boot partition's ramdisk is the recovery ramdisk** (contains
`sbin/recovery`, `sbin/adbd`, `init.rc` with recovery services). Normal boot runs the kernel with
`system` mounted as root. Magisk patches this ramdisk — the same shape the Xiaomi X04G used.

### Stock security props (ramdisk `prop.default`)
```
ro.secure=1   ro.adb.secure=1   ro.debuggable=0   persist.sys.usb.config=none
```
So stock has **no ADB**. Magisk's boot `on boot` overlay flips `ro.secure`/`ro.adb.secure`→0,
`ro.debuggable`→1 and brings up adbd — that's how we get a shell.

### fstab (`fstab.mt8167`)
`system`, `vendor`, `oem` mount **ro with `avb`**; `userdata` is `encryptable` (FBE) with metadata on
a separate partition. Saved: [`research/ramdisk/`](../research/ramdisk/).

## DTB → DTS (for the later Linux port)
Decompiled the appended DTB: [`research/dts/boot_b-mt8167.dts`](../research/dts/boot_b-mt8167.dts)
(identical in both slots). Highlights:
- SoC `mediatek,mt8167`, CPU **Cortex-A53** (so 64-bit capable, though stock runs a 32-bit kernel).
- **`bootargs = "console=ttyS0,921600n1 root=/dev/ram initrd=…"`** — unlike the X04G, the **UART
  console is already enabled** at 921600 baud on ttyS0. Useful for bring-up/debug via the TP pads.
- Audio: `mediatek,mt8167-afe-pcm` + built-in `mt6392`/`mt8167` codec, and a **TAS5782M** speaker amp
  (`pins_tas5782m_reset_mute`). This is the key data for getting sound working under Linux later.
- Buses present for peripherals: i2c@ (×6), i2s (×7), spi (×18 refs), mmc (×31 refs).

## AVB / vbmeta
`vbmeta_a` and `vbmeta_b`: AVB0, **avbtool 1.2.0, flags = 0** (verification is defined, not disabled
in the image). The bootloader is now **unlocked** (step 05: `secure: no`), and on an unlocked
MediaTek LK, AVB verification only warns ("device can't be trusted" splash) rather than refusing to
boot a modified image. The X04G confirmed a magiskboot-repacked boot works **without touching
vbmeta**. So: no vbmeta change is planned. If a modified boot is ever refused, the fallback is
`fastboot flash vbmeta --disable-verity --disable-verification` using the stock vbmeta — not needed now.

## Can we RAM-test with `fastboot boot`?
**No.** The LK fastboot (strings in `lk_a`/`lk_b`) implements `getvar`, `download`, `flash`, `erase`,
`continue`, `reboot`, `reboot-bootloader`, `unlock`, and a few `oem` verbs — but there is **no `boot`
command**. This MediaTek LK cannot RAM-load a boot image. So a patched image can't be test-booted;
it has to be flashed to `boot_b`, and the undo is flashing the stock image back (we have it, verified
in three places).

## Patched image (built, not flashed)
Built with official Magisk **v26.1** (APK sha256 `ae1a02b1…705dccb`, matching the X04G script), using
`magiskboot` + `boot_patch.sh` with the X04G overlay approach.

- Output: `lenovo-smart-clock-backup\boot_b-magisk.img`
- **SHA256: `1892a6ee7754c9e90f80ce195df5d5cee43d86b764969b3eedcdc506bb2c34cb`** (33,554,432 bytes)
- Verified after repack: **kernel is byte-identical to stock boot_b**; only the ramdisk changed —
  `init` replaced by `magiskinit` (stock init backed up to `.backup/init`) and an `overlay.d/` added
  with `init.adb.rc`, `magisk32.xz`, `stub.xz`.
- **Safety change vs the X04G script:** their `init.adb.rc` also starts `rootshell` — an
  **unauthenticated root shell on TCP 1337, bound to 0.0.0.0** (anyone on the LAN gets root). I
  removed that. Our overlay ([`research/init.adb.rc-overlay.txt`](../research/init.adb.rc-overlay.txt))
  enables **USB ADB only**. (`rootshell.sh` is still present in the image but nothing starts it.)

The `.img` is gitignored (not pushed); its hash is recorded here and should be added to
`SHA256SUMS.txt` in the backup folder.

## Proposed device test sequence — **DO NOT RUN until Eric says go**
Writes `boot_b` only. Current active slot is **b**, so this is the slot that boots.

1. **Flash** (BROM, most reliable): Vol+ replug to BROM, then
   `python mtk.py w boot_b ..\lenovo-smart-clock-backup\boot_b-magisk.img --noreconnect`
   (Alternative, since we're unlocked: `fastboot flash boot_b boot_b-magisk.img`.)
2. **Boot normally** (power adapter). Expect an "unlocked / can't be trusted" splash for ~5 s, then
   normal boot. On the PC, watch for a USB ADB device; `adb devices` should show the clock and, thanks
   to `ro.adb.secure=0`, give an **authorized root shell** (`adb shell`, `adb root`).
3. **If it bootloops or no ADB:** Vol+ replug to BROM and restore stock:
   `python mtk.py w boot_b ..\lenovo-smart-clock-backup\boot_b.bin --noreconnect`
   (full re-lock later, if wanted: `mtk w seccfg ..\lenovo-smart-clock-backup\seccfg.bin`).

Once ADB is up we can read the audio/display drivers, `/vendor` libs, and kernel config from the live
device — the data needed to scope the Linux port.

## Undo summary
- Stock boot: `w boot_b boot_b.bin` (verified copies on C:, D:, USB E:).
- Re-lock: `w seccfg seccfg.bin`.
