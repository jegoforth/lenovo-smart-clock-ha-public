# 16: dm-verity hashtree rebuild, v4–v8 images, clock on the network (2026-12-10/11)

## Finding: the avb fstab flag was not the blocker; dm-verity was
- `system_a-root-v1.bin` already had `,avb` removed from `/`, `/vendor`, `/oem` in
  both `/fstab.mt8167` and `/fstab.mt8516`. Its only other change is `/default.prop`
  (`ro.secure=0`, `ro.adb.secure=0`, `ro.debuggable=1`, `persist.sys.usb.config=adb`).
  So a "v4 = v1 minus avb" image would have been byte-identical in content to v1.
- `vbmeta_a` holds a hashtree descriptor for `system` (sha1, salt `48e1655e…`, root
  `08e61dc3…`) and a kernel-cmdline descriptor that puts `dm="… verity …" root=/dev/dm-0`
  on the cmdline. Every modified system image kept the **stock** hashtree, so any edit
  broke verity, and dm-verity (restart mode) reset the board. This explains every failed
  system edit so far (including the earlier "libsepol round-trip" and 3-byte prop tests).
- The fix: regenerate the hashtree for the edited filesystem and write the new root
  digest into `vbmeta_a` (descriptor + `dm=` line) and the system footer vbmeta. The
  signature no longer matches, which the unlocked bootloader accepts.
- The generator (salted sha1, digests zero-padded to 32 bytes, top level first) reproduces
  the stock tree and root `08e61dc3…` byte-for-byte from `system_a.bin`.

## Cycle 1 (flashed 21:17 EST): stock boot_a + system_a-root-v4 + vbmeta_a-v4
- `system_a-root-v4.bin` = root-v1 + `service.adb.tcp.port=5555`, `persist.adb.tcp.port=5555`
  in `/default.prop`, hashtree rebuilt (root `6d88e387…`). SHA256 `4e813a5e…df63`.
- `vbmeta_a-v4.bin` = stock vbmeta_a with root digest swapped. SHA256 `62868a57…6b31`.
- `boot_a` = stock `boot_a.bin` (SHA256 `d86df603…374d`).
- `set_active a` + `reboot-bootloader` reset slot A to retry 7 / unbootable no, then `reboot`.
- Result: **no reset loop** (never came back to fastboot in 25+ min, unlike every earlier
  attempt), but the clock never joined Wi-Fi (MAC <wifi-mac> absent from a /24
  sweep) and nothing listened on 5555. Most likely the kernel and init are now fine and the
  framework hangs (the XDA thread reports stock systems hanging at boot animation with AVB
  off). Without Wi-Fi there is no way in, and USB is host-mode once Linux runs.

## v5 diag image (built, not flashed)
`system_a-v5-diag.bin` (SHA256 `5948f8cb…f7a5`) + `vbmeta_a-v5.bin` (SHA256 `a40e862b…0f23`):
stock `system_a` plus
- fstab without `avb` (same as root-v1), stock `/default.prop`
- `/sepolicy`: stock policy with only the permissive bitmap set for all 1127 types
  (bitmap transplanted from the libsepol-written `sepolicy-permissive-valid.bin`; every
  other byte identical to stock; seinfo reads it fine)
- `/system/etc/init/zz-clockdiag.rc` + `/system/etc/clockdiag.sh`: from post-fs-data,
  snapshots dmesg / logcat / getprop / ps / ip into `/data/clockdiag/` every 15 s, runs a
  root shell on TCP 2323 (`toybox netcat -L`), and at ~3 min, if wlan0 has no address,
  brings Wi-Fi up by hand from `WifiConfigStore.xml` with wpa_supplicant and static
  <clock-ip>/24.
- hashtree rebuilt, root `781fe9f7…`; e2fsck clean.
If the permissive policy is rejected, init panics into the bootloader: visible and recoverable.

## 2026-12-11 morning: v5 → v8, clock on the network
- v5 booted to the Lenovo logo + spinning dots; slot A marked successful. Diag service never
  started: Android 8.1 init refuses a service with no `seclabel` even when permissive.
- v7 (`seclabel u:r:shell:s0` + USB-stick log copy) logs showed **Android fully boots**
  (`sys.boot_completed=1`, verifiedbootstate orange, veritymode enforcing on our hashtree).
  The dots are `com.google.android.apps.mediashell` (Cast) crash-looping: it cannot load its
  factory Cast credentials through the TEE keymaster on an unlocked device
  ("Failed to load factory credentials", KM_UREE error). Google's Cast UI will not run unlocked.
- /data had been wiped earlier (no saved Wi-Fi). A private wpa_supplicant fails (config parse
  error, and the framework restarts its own). Working method: write the network into
  `/data/misc/wifi/WifiConfigStore.xml` (system:system 0600, wifi_data_file) and
  `setprop ctl.restart zygote`; the framework connects with DHCP.
- v7's once-per-boot marker lived in /data, so the stick command never re-ran. v8 keys it on
  the stick (`clockdiag/cmd_out.txt` absent → run). SHA256 system_a-v8-diag.bin `677f150f…dd5f`,
  vbmeta_a-v8.bin `c7746614…4d69`.
- 07:51 EST: clock on the home Wi-Fi at <clock-ip>. Root shell on TCP 2323 works. Installed the PC's
  adb key in /data/misc/adb/adb_keys → `adb connect <clock-ip>:5555` works (shell uid).
  mediashell disabled with `pm disable`.

## Hardware survey (2026-12-11, from the root shell)
- SoC 2 cores reported (ARMv8, 32-bit userspace armeabi-v7a, API 27), RAM 975 MB, /data 4.8 GB (3.4 GB free).
- Display 480x800 portrait panel (density 240), ~57 Hz. Touch: `mtk-tpd` multitouch 480x800, 5 slots. Keys: `mtk-pmic-keys` (VOLUMEDOWN, POWER).
- ALSA card `mt-snd-card`: pcm0 I2S8CH Playback, pcm1 TDM_Capture (2–8 ch), pcm2 MultiMedia1_Capture (VUL),
  pcm3 DL1_AWB_Record, pcm4/6 MultiMedia playback, pcm5 BT capture.
- Raw ALSA tests with static tinyalsa 1.1.1 (newer tinyalsa fails with EBADFD on this 4.4 kernel):
  TDM_Capture at 8 ch / 32-bit / 16 kHz gives two live, correlated channels (corr 0.66) at about −80 dBFS
  (very quiet; gain or routing probably not set as the audio HAL would). A 1 kHz tone played on pcm0 was not
  picked up, so either the amplifier (TAS5782M) is not initialised without the HAL, or the mic path is not
  fully configured. Conclusion: use the Android audio HAL (AudioRecord/AudioTrack) rather than raw ALSA.
