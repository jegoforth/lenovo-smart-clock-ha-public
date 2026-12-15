# 34. Second tester wanted: TECHO5 update slots on the Smart Clock

TECHO5 merged the Smart Clock's board support ([HuskerMinion/techo5#990](https://github.com/HuskerMinion/techo5/pull/990)).
The next stage is two root filesystem slots in `system_a`, so the clock can take TECHO5 updates and fall
back by itself when one goes wrong. On the first clock every check below passed: an update into the other
slot, a failed update rolling back, a power cut mid-update, rescue on request, no good slot, and a slot
that can't start. Before this goes upstream, TECHO5's maintainer asked for a **second person with their own
clock** to repeat it. This page is for that person.

Expect about two evenings: one to unlock and back up the clock (if you haven't), one to build, flash and
run the checks.

## Who can test

You need a **1st gen** Lenovo Smart Clock (CD-24501F, MediaTek MT8167) that you're willing to convert for
good: the AVB unlock is permanent, and Google Assistant and Cast stop working.

- A USB-A to USB-A cable, and a PC with Python 3, [mtkclient](https://github.com/bkerler/mtkclient) and
  Android platform tools (`fastboot`).
- A Linux machine or WSL for the build, with `e2fsprogs`, `qemu-user-static` (binfmt for arm), `uidmap`,
  `python3` and network access to the Alpine mirror.
- Home Assistant with ESPHome and an Assist pipeline.
- Comfort with a shell, fastboot and SSH.

Do steps 1 to 4 of the [README](../README.md) first: identify the modes, take the **full mtkclient backup**
(keep two copies with SHA-256 hashes), unlock the bootloader, and unlock AVB using the
[XDA thread](https://xdaforums.com/t/lenovo-smart-clock-bootloader-avb-unlock-firmware-region-changer-kernel-source.4130295/).
The Android steps are optional for this test; see Wi-Fi below for why you may still want step 6.

## Build the image from your own backup

You build two files: `system_a-store.img` (the slot store, holding your clock's own Lenovo files) and
`vbmeta_a-linear.img` (your stock vbmeta with its verity table swapped for a writable linear one). Both
contain your clock's own data: never share them.

1. Get the code and inputs:
   ```
   git clone -b sparrow-slots https://github.com/jegoforth/techo5 && cd techo5
   python3 tools/fetch-inputs.py
   ```
2. Download the files from this repository's **tester release** (see the Releases page): the sparrow
   rootfs tarball (TECHO5 only, no Lenovo files), the broken test tarball, and `tinymix`, `tinyplay` and
   `i2cseq` for `inputs/sparrow/`. Check their SHA-256 against the release notes.
3. Pull your clock's Lenovo files out of your backup (the Wi-Fi driver must come from **stock
   `system_a`**, not `system_b`):
   ```
   bash tools/linux/sparrow/unit-files.sh backup/system_a.bin backup/oem_a.bin unit
   ```
   It should report the amplifier and microphone tables as 11, 1666 and 46 writes.
4. Make an SSH key for rescue access (`ssh-keygen -t ed25519 -f clock_key`), then build the store:
   ```
   sudo bash tools/linux/sparrow/mkstore.sh -r sparrow-rootfs.tar.gz -u unit -k clock_key.pub -o system_a-store.img -s 'trial 3'
   ```
5. Make the linear vbmeta from your own stock vbmeta:
   ```
   python3 tools/linux/sparrow/vbmeta-linear.py backup/vbmeta_a.bin vbmeta_a-linear.img
   ```
   It refuses a vbmeta that isn't stock (flags set, already linear, or no verity line).

Record the SHA-256 of both outputs for your report.

## Flash, first boot, Wi-Fi

**Safety:** never have the USB cable to the PC connected while Android or Linux is running; the clock's
port drives 5 V and can back-feed your PC. Use the cable only in fastboot.

1. Power the clock off. Plug the USB cable into the clock, then hold **Vol+** while plugging in power.
   Fastboot shows nothing on screen; check that your PC sees a fastboot device.
2. Flash, and reset slot A's tries:
   ```
   fastboot flash system_a system_a-store.img
   fastboot flash vbmeta_a vbmeta_a-linear.img
   fastboot set_active a
   fastboot reboot
   ```
3. **Unplug the USB cable** as soon as it reboots. If it stays in fastboot, pull power for 5 seconds and
   plug it back in without holding anything.
4. The TECHO5 logo should appear within about 7 seconds and the clock face soon after.

**Wi-Fi:** the tested path is a network Android already saved. If you did README step 6 (the USB stick
that saves your Wi-Fi in Android), the clock joins that network by itself about 13 seconds after boot.
Without it, TECHO5's on-screen setup and sign-in hotspot should take over, but that path hasn't been tested
on this clock yet: say in your report which one you used.

Then add the clock in Home Assistant (ESPHome discovery, a device named "Smart Clock" with a short code)
and give it a wake word. SSH in with `ssh -i clock_key root@<clock-ip>`. The host key changes every boot,
so expect a warning.

## The checks

Run them in order over SSH, about an hour in all. `slotctl` is at `/usr/local/sbin/slotctl`;
`slotctl status` shows each slot's state. Copy tarballs to the clock's `/data` with `scp` before
installing.

| # | What you do | What should happen |
| --- | --- | --- |
| 1 | Nothing: first boot after flashing | Slot a boots on trial, then `slotctl status` shows `slot a: good` about 5 minutes after boot. The wake word answers. |
| 2 | `slotctl install /data/sparrow-rootfs.tar.gz`, then `reboot` | Boots slot b on trial, commits good after 5 minutes. Voice still answers. |
| 3 | `slotctl install /data/slot-test-broken.tar.gz`, then `reboot`, then wait | The broken slot reboots itself every 2 minutes, 3 times, is marked bad, and the clock falls back to the good slot by itself (about 10 minutes). |
| 4 | Install the good tarball again, `reboot`, and pull the power for 5 seconds as soon as SSH answers | Boots the same slot again on trial with one fewer try, then commits good. |
| 5 | `slotctl rescue`, then `reboot` | Rescue mode: the backlight blinks twice every 3 seconds, and SSH answers as `techo5-rescue`. A plain `reboot` there brings back the normal clock. |
| 6 | `slotctl rw`, write `bad` into `/store/slots/a.state` and `b.state`, `slotctl ro`, `reboot` | Rescue mode by itself (blink, SSH). Recover with `STORE=/ slotctl switch a` and `reboot`; slot a commits good. |

**Report** each check as passed or not, with what you saw, in the forum thread or an issue here. Attach
`slotctl status`, `/data/techo5-linux/init.log` and `/run/boot.log` from the end, plus the unit-files
counts and which Wi-Fi path you used. Leave out serial numbers, MAC addresses, IP addresses and Wi-Fi names.

## Getting back

- **Rescue mode** (double blink): SSH in with your key and run `STORE=/ slotctl status`, then
  `STORE=/ slotctl switch a` (or `b`) and `reboot`. A FAT USB stick with your public key in
  `techo5-rescue/authorized_keys` also works.
- **Fastboot** is always there below everything: Vol+ while plugging in power, with the USB cable in
  first. Flash your backup's `system_a.bin` and `vbmeta_a.bin` back (plus `fastboot set_active a`) to
  return to stock Android.
- **The bootloader's own counter:** the store marks slot A successful on every boot. If the clock ever
  drops into fastboot by itself, `fastboot set_active a` and a reboot reset that counter.
