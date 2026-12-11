# 22. v11 and v12: the Linux `/init` runs (2026-12-11)

## v11 (20:00 UTC)
No beeps, the backlight stayed on, no Wi-Fi (the router's entry for the clock showed only the
reserved IP, with no signal or traffic), nothing on the stick. Slot A used one try.

## v12 (20:08 UTC): proof and a log
v12 adds a timer: 240 s after boot it writes its state into the kernel log and calls
`reboot(RESTART2, "bootloader")`. The clock **went into fastboot by itself**, so our `/init` runs.
A warm reboot keeps the MediaTek RAM console, so after restoring v9b, Android's `/proc/last_kmsg`
(readable from `adb shell`) held v12's whole log. Findings:

| Area | What the log showed | Cause / fix in v13 |
|---|---|---|
| `/init` | Starts 1.76 s after kernel start, as PID 1 | works |
| Partitions | `vendor_a` and `userdata` not mounted, so no Wi-Fi credentials | mount points were created with `mkdir` on the read-only (dm-verity) root, which fails. v13 keeps `/vendor` in the image and mounts the rest under `/run` |
| Wi-Fi | `insmod` OK, `wlan0` up, MAC same as Android; never associated (no credentials) | follows from the line above |
| Sound | card `mt-snd-card` with the same 7 PCMs as Android; `tinyplay` on hw:0,4 fails with `ASoC: no backend DAIs enabled for DL1 Playback` | v13 applies Android's 34 initial mixer settings from `/vendor/etc/mixer_paths_0.xml` first |
| USB stick | no `/dev/sd*`; `mt_usb` `cmode=1`; VBUS never driven | MediaTek's OTG driver appears to start ID-pin (host) detection only after a gadget is bound to the UDC (Android's init does this). v13 binds a minimal configfs MIDI gadget to `musb-hdrc` |
| Backlight | no visible pulse; at shutdown `disp_pwm` reported it had never been set (`old = -1`) | LED-class writes don't reach `disp_pwm` without the display stack. v13 also tries the red/green/blue LEDs |
| Kernel noise | `bad syscall 397` (statx, not in 4.4): musl falls back, harmless | none needed |

## v13 (built, not flashed)
Sources in [research/v13](../research/v13). The 240 s auto-fastboot and log dump are kept. The dump
now includes mixer state and the last 120 kernel log lines.

`system_a-v13-linuxtest.bin` sha256 `ff5d4896e71780693c0746f315c00f5d292470d41448e176d2d1ff2df2de3009`
(verity root `d386d0c91b20045274a02cabf953718c6d5aeb67`), `vbmeta_a-v13.bin` sha256
`bf1d09d9d4e4ee8b1e6cad9626db2bfbe790274f9ec35d1b0fcb334f85026bbe`.

## Test loop that needs no screen
1. Vol+ with the PC cable in, then flash the test image. Unplug the cable.
2. After about 4 minutes the clock drops into fastboot by itself. Plug the cable back in.
3. Flash v9b and run `fastboot reboot` (a warm reboot keeps the log). Then read `adb shell cat /proc/last_kmsg`.
