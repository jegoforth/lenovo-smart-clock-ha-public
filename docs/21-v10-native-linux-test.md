# 21: v10, the first native Linux test image (built, not flashed yet)

Stage B of [docs/18](18-techo5-port-plan.md), smallest step: does the clock's stock 4.4.95 kernel
run a plain Linux userspace from system_a, and does the MT7668 Wi-Fi come up with the vendor module
outside Android?

## What is in it
- Alpine Linux 3.25.0 armv7 minirootfs (sha256 checked) plus `dropbear`, `wpa_supplicant`, `iw`,
  `busybox-extras`, installed with `apk.static` and checked against Alpine's signing keys.
- [research/v10/init](../research/v10/init) as `/init`. The kernel already runs `/init` from the
  dm-verity root (`skip_initramfs root=/dev/dm-0 init=/init`), so nothing else changes: boot_a,
  the bootloader and slot B stay stock.
  - The kernel has no devtmpfs, so `/dev` is a tmpfs filled by busybox `mdev`, which is also the
    hotplug helper (the kernel falls back to it for firmware requests).
  - Mounts the USB stick, reads `clockwifi.txt` from it (never logged), inserts
    `wlan_drv_gen4_mt7668.ko` exactly as Android's `wmt_loader` does (no parameters), runs
    `wpa_supplicant` + `udhcpc`, starts `dropbear` (SSH, public-key only, PC key baked in),
    and copies its log, dmesg, network and process state to `linuxtest/` on the stick every 20 s.
  - Never opens `/dev/watchdog` (on Android nothing feeds it, so it is not running).
  - Writes nothing to the eMMC: root is read-only, everything else is tmpfs; userdata (Android's
    /data, with the TECHO5 Panel setup) is not even mounted.
- The MT7668 Wi-Fi and BT modules come from the stock system image, firmware
  (`WIFI_RAM_CODE_MT7668.bin`, `WIFI_RAM_CODE2_SDIO_MT7668.bin`, `mt7668_patch_e2_hdr.bin`,
  `EEPROM_MT7668.bin`, `wifi.cfg`) from the stock vendor image, all into `/lib/firmware`.
- `/sbin/rebootto` (static, [rebootto.c](../research/v10/rebootto.c)): `rebootto bootloader`
  should reboot straight into fastboot, so going back may not need Vol+.
- ext4 with system_a's exact geometry (128983 4K blocks) and no features kernel 4.4 lacks; hash tree
  rebuilt (root `d85e7ca35e7d6ba170806ac24cd40ee3d72fa0c3`) and vbmeta patched as for v4–v9b.

Images (not in the repo): `system_a-v10-linuxtest.bin` sha256
`0a98faf0aedaca997e194771281b5b749d9c16ee19383b62b2b179b160d09ea8`, `vbmeta_a-v10.bin` sha256
`10b4508928964758eddd2299e6dc31eb4dcfd98c49a316d53d9a7b3004951c1a`. Build: [b10.sh](../research/v10/b10.sh).

## Test plan
1. USB stick (with `clockwifi.txt`) stays in the clock. Vol+ power-on to fastboot, PC USB cable in.
2. `fastboot flash system_a system_a-v10-linuxtest.bin`, `fastboot flash vbmeta_a vbmeta_a-v10.bin`,
   `fastboot set_active a`, `fastboot reboot-bootloader`, `fastboot reboot`. Unplug the PC cable.
3. Expected: no Android UI (the screen probably keeps the boot logo or goes dark). Success is SSH
   on the clock's address, or at least `linuxtest/log.txt` on the stick.
4. Back to Android: `rebootto bootloader` over SSH (or Vol+), then flash v9b system_a + vbmeta_a.
   /data was never touched, so TECHO5 Panel, its HA pairing and "Hey Elspeth" come back as they were.

Each Linux boot uses one of slot A's 7 boot attempts (nothing marks it successful); flashing back
resets them with `set_active a` + `reboot-bootloader`.

## Result (2026-12-11, 17:22–17:33 UTC)
- Flashed, booted twice (the second time with the USB stick already in). No Lenovo logo was seen on
  the second boot, the clock never joined Wi-Fi (router and LAN scan agree), the stick's activity
  light never lit and the stick has no `linuxtest/` folder.
- Back in fastboot, slot A had **5** of 7 tries left: only the two power-ons were counted. This
  kernel reboots at once on a panic (`CONFIG_PANIC_TIMEOUT=-1`), so a failed `/init` would have
  boot-looped and used up the tries. The kernel most likely ran v10's `/init`, which then never saw
  the USB stick. Without the stick it had no Wi-Fi credentials, so no network either.
- Also missed: the Wi-Fi driver loads `TxPwrLimit_MT76x8.dat` (vendor `/firmware`), not in v10.
- Restored v9b (slot A back to 7 tries): Panel, HA pairing and the custom wake word returned at 17:34.

## v11 (built, not flashed)
[research/v11/init](../research/v11/init) fixes the above and makes progress visible without the
stick or the network:
1. the screen backlight flashes 3 times as soon as `/init` runs;
2. one chime (2 s, 1 kHz, quiet) through the speaker using the route from docs/17;
3. Wi-Fi credentials come from Android's own saved networks: userdata is mounted read-only with
   `noload` (no journal replay, nothing written). The stick is optional, with a 20 s wait;
4. all vendor firmware (including `TxPwrLimit_MT76x8.dat`);
5. two chimes when wlan0 gets an address; SSH (key only) as before; every step also goes to the
   kernel log.

`system_a-v11-linuxtest.bin` sha256 `9f08aecdb40cf73ae4cf1a1137b223e38937f5755cf5f38317b47ec596e922d1`
(verity root `7fba6d3428b5e3b1def434034b2267a1d256c295`), `vbmeta_a-v11.bin` sha256
`357d15af47fa08bc702e1979c041bff903994a8cab95d2f246434a62396b1ce8`.

Checked before flashing v11: userdata is **not** encrypted on this clock. The fstab line is
`encryptable=<metadata>` (optional full-disk encryption, never turned on), not `fileencryption=`,
and Android reports `ro.crypto.state=unencrypted` with `ro.crypto.type` empty. So
`/data/misc/wifi/WifiConfigStore.xml` is plain text on disk. v11 mounts userdata with `ro,noload`,
so there is no journal replay and no write even after a power cut.
