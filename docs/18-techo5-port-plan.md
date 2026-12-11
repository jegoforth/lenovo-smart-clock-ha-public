# 18: Plan for running TECHO5 on the Lenovo Smart Clock (gen 1)

Written 2026-12-11, after the clock was running as an HA voice satellite (Ava) on Android.
TECHO5 = HuskerMinion/techo5: an Alpine Linux armv7 image plus one Go daemon (`echod`) that talks to
Home Assistant over the ESPHome API (voice satellite, media player, screens, updates).

## Why this clock fits TECHO5 well
TECHO5 already runs on the **Echo Dot 3rd gen (`donut`) and Echo Input (`cupcake`)**, which are the
same MediaTek MT8516 platform as this clock:

| | Echo Dot 3 (`donut`, TECHO5) | Lenovo Smart Clock gen 1 |
|---|---|---|
| SoC | MT8516 (DT `MT8167B`), 4x Cortex-A35 | MT8167A (DT `mediatek,mt8167`), Cortex-A35 (4 possible, 2 online) |
| Kernel | vendor 4.4.22 arm64, 32-bit userspace | vendor 4.4.95 arm64, 32-bit userspace |
| Sound machine | MT8516 reference | `mediatek,mt8516-mt7668-ref` |
| Mics | TDM capture, card 0 device 1, S32 | TDM capture, card 0 device 1, S32, 2 live ch |
| Echo ref | `DL1_AWB_Record` | `DL1_AWB_Record` (device 3) |
| Speaker | DL1 -> I2S amp (TAS2770, I2C) | DL1 (device 4) -> I2S amp, not on I2C (see docs/17) |
| Wi-Fi/BT | MT7668 SDIO, vendor modules | MT7668 SDIO, `wlan_drv_gen4_mt7668.ko` + `btmtksdio.ko` |
| Screen | none | 480x800 DSI (shown landscape 800x480), `/dev/graphics/fb0` 32 bpp, DRM card0 |
| Touch | none | FT6336 (I2C 0x38), `mtk-tpd` input, 5 points |
| RAM | 512 MB | 1 GB |
| Unlock | kamakiri (BROM exploit) | bootloader already unlocked, our dm-verity method |

So the TECHO5 path for this clock is a **donut-style port** (stock vendor kernel, vendor Wi-Fi
modules, Alpine armv7, `echod`) plus a **screen and touch** like the Echo Show builds.

## Stage A: TECHO5 Panel app (no flash, possible now)
TECHO5 Panel (HuskerMinion/techo5-panel) is an Android app with the same `echod` daemon inside,
for Android 7.1+ (API 25+) ARM tablets, 32-bit included. It becomes the device's home screen and shows
up in HA as an ESPHome device with TECHO5's entities, screens, timers and update card.
- The clock is API 27, armeabi-v7a, so it qualifies. Latest release v0.1.495965 (2026-12-11).
- This would replace Ava and put the clock on TECHO5's daemon, settings and HA entities today.
- Being the home screen also fixes "start at boot" without the v9 boot hook.
- Install = `adb install`, allow the microphone, add in HA within 15 minutes. Undo = uninstall.
- Open questions: the panel scales a landscape canvas to the screen, so 800x480 should be fine;
  audio goes through Android, which already works.

## Stage B: native TECHO5 (Alpine on system_a, stock kernel)
How the clock boots today makes this unusually easy: LK boots `boot_a` (stock kernel, no ramdisk use:
`skip_initramfs`), the kernel sets up dm-verity from the `dm=` line in vbmeta_a and mounts
**system_a as root** (`root=/dev/dm-0`), then runs `/init` from it. We can already rebuild system_a's
verity tree and vbmeta_a (docs/15, docs/16). So:

1. **Root filesystem**: an Alpine armv7 ext4 image laid out to the same geometry as system_a
   (filesystem 128983 4K blocks = 528314368 bytes, hash tree at 528314368, FEC after it), with
   `/init` as a small shell shim that mounts /proc, /sys, /dev, `vendor_a` (read-only, for firmware)
   and userdata, then execs OpenRC. Root stays read-only (TECHO5 also runs read-only roots).
2. **Verity**: regenerate the hash tree with our `hashtree.py`, put the new root digest into vbmeta_a
   with `patchvb2.py`; boot_a stays stock. FEC data is stale but the kernel only uses it on errors.
3. **Kernel modules and firmware**: copy `wlan_drv_gen4_mt7668.ko` and `btmtksdio.ko` from
   system_a's `/system/lib/modules/4.4.95+/`, firmware `WIFI_RAM_CODE_MT7668.bin`,
   `mt7668_patch_e2_hdr.bin`, `EEPROM_MT7668.bin`, `wifi.cfg` from `/vendor/firmware`. Load order and
   the "never unload" warning from TECHO5's donut notes apply. Bluetooth stack modules can be built
   for 4.4.95 the way TECHO5 builds them for 4.4.22 (`build-bt-modules.sh`) once we know the vermagic.
4. **Wi-Fi**: wpa_supplicant with TECHO5's MT7668 patch (no WMM replay counters), credentials from
   the TECHO5 setup flow or a file on userdata.
5. **Audio**: the four mixer settings in docs/17, playback hw:0,4, capture hw:0,1 48 kHz S32 2 ch.
6. **Screen and touch**: `/dev/graphics/fb0` (480x800 portrait, 32 bpp, triple-buffered) or DRM;
   touch from the `mtk-tpd` input device; backlight via the SGM37603A LED class device.
7. **echod**: build `echod-arm` with the donut tags as a starting point and add a `clock` device
   profile (audio routes, mics, screen rotation, buttons: Vol- and Power only). Discuss upstream with
   the TECHO5 maintainer before writing a device profile, so it lands in TECHO5 rather than a fork.
8. **Writable store**: userdata (`mmcblk0p29`, ext4, 4.8 GB) holds Android's /data today; TECHO5 on
   the Dot 3 keeps its store in a directory on userdata, which we can copy.

Recovery stays simple: Vol+ at power-on still reaches fastboot (LK untouched), and flashing
system_a + vbmeta_a with v8/v9 brings Android back. Slot B and all bootloader partitions stay stock.

### First Linux milestone (smallest test)
A v10 system_a containing a static busybox `/init` that brings up Wi-Fi with the vendor module and
starts dropbear/telnet plus a log writer to the USB stick, with Android files kept on the image, so we
learn whether the kernel and Wi-Fi work outside Android before building the full Alpine image.

## Mainline (later, optional)
No postmarketOS port exists for this clock. The Xiaomi Mi Smart Clock (also MT8167) runs a
near-mainline 6.11 kernel in postmarketOS, and 2026 kernel patches for MT8167 cite Lenovo Smart Clock
sources. A mainline kernel would need a boot_a change and DT work; the vendor-kernel route above is
the one TECHO5 itself uses on MT8516, so it comes first.

Sources: TECHO5 README/devices.md and techo5-dot hardware-donut.md (HuskerMinion), techo5-panel
README, postmarketOS wiki page for the Xiaomi Mi Smart Clock (xiaomi-x04g).
