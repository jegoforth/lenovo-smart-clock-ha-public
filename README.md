# Lenovo Smart Clock → Home Assistant voice satellite

Turn a **Lenovo Smart Clock (1st gen, CD-24501F)** into a local Home Assistant voice satellite
and touch panel. The clock runs [TECHO5 Panel](https://github.com/HuskerMinion/techo5-panel), the
Android build of [TECHO5](https://github.com/HuskerMinion/techo5), so it shows up in Home Assistant as an
ESPHome device with a wake word, microphones, speaker, timers and screens. This project follows TECHO5's
design choices, and the longer-term plan is a native TECHO5 (Alpine Linux) build: see
[docs/18](docs/18-techo5-port-plan.md).

> **Read this first.** This is an advanced, at-your-own-risk hack, tested on one clock so far. It
> permanently unlocks the clock's verified boot, wipes its user data, and Google Assistant and Cast stop
> working. Keep the full backup from step 2: it is the only way back to stock.

## What you need

- A Lenovo Smart Clock, **1st gen** (MediaTek MT8167). Other models (Smart Clock 2, Smart Clock
  Essential) haven't been tested.
- A Windows or Linux PC with Python 3, [mtkclient](https://github.com/bkerler/mtkclient) and Android
  platform tools (`adb`, `fastboot`). On Windows, a Linux shell (WSL) helps for the image build.
- A **USB-A to USB-A** cable for the clock's rear USB port, and a small FAT32 USB stick.
- About 3 GB of free disk space for the backup.
- Home Assistant with the ESPHome integration and an Assist pipeline (wake word, speech-to-text, TTS).

## ⚠️ Safety rules

- **Never have the clock on wall power and the A-to-A cable connected while Android is running.** Once
  the kernel boots, the clock's USB port drives 5 V (host mode) and can back-feed your PC's port. Use the
  cable only for BROM/fastboot, and unplug it as soon as the Lenovo logo appears. Details:
  [docs/10](docs/10-recovery-adb.md), [docs/11](docs/11-usb-mode-and-slotb.md).
- Back up everything before writing anything, and check the backup's hashes.
- Write only the partitions named below. Leave slot B and all bootloader partitions stock, so Vol+
  fastboot and BROM always remain as a way back.
- Any change to `system_a` needs its dm-verity hash tree rebuilt and the new root hash written into
  `vbmeta_a`, or the clock resets in a loop ([docs/16](docs/16-verity-hashtree-v4-v8-network.md)).

## Steps

### 1. Get the PC talking to the clock
Hold **Vol+** while plugging in power to reach fastboot, and use BROM mode (mtkclient waiting, then a Vol+
replug over USB only) for raw partition access. How to identify both modes and install drivers:
[docs/01](docs/01-identification.md), [docs/02](docs/02-fastboot-getvar.md).

### 2. Take a full backup
Read every partition with mtkclient (about 2.3 GB, use `--noreconnect`), plus the eMMC boot1/boot2 areas,
and record SHA256 hashes. Keep at least two copies. Guide: [docs/04](docs/04-backup.md).

### 3. Unlock the bootloader
`python mtk.py da seccfg unlock --noreconnect` writes only the `seccfg` partition. `fastboot getvar all`
should then show `unlocked: yes`, `secure: no`. Guide and undo: [docs/05](docs/05-unlock.md).

### 4. Unlock AVB (verified boot)
The clock also has Android Things' own verified-boot lock, which the bootloader unlock does not remove.
Follow the XDA thread
[Lenovo Smart Clock (Bootloader/AVB unlock, Firmware, Region Changer, Kernel Source)](https://xdaforums.com/t/lenovo-smart-clock-bootloader-avb-unlock-firmware-region-changer-kernel-source.4130295/)
for this step; this repository does not include those files. Afterwards `fastboot getvar at-vboot-state`
should report `avb-locked: 0`. This unlock is permanent.

### 5. Build the modified system image from your own backup
Lenovo's firmware isn't redistributable, so you build the image from your own `system_a` and `vbmeta_a`
backup. The modified image:
- removes `avb` from the fstab and sets SELinux to permissive,
- adds a small boot service (`/system/etc/clockdiag.sh`, [research/v9/clockdiag-v9b.sh](research/v9/clockdiag-v9b.sh))
  that turns on adb over Wi-Fi (port 5555), keeps logs, and runs a `clockcmd.sh` from a USB stick once,
- gets a rebuilt dm-verity hash tree ([hashtree.py](research/v4-v8-tools/hashtree.py)) with the new root
  hash patched into `vbmeta_a` ([patchvb2.py](research/v9/patchvb2.py)).

How each piece was built and checked: [docs/16](docs/16-verity-hashtree-v4-v8-network.md) and
[docs/19](docs/19-techo5-panel-and-v9b.md). There is no one-command build script yet. Before you use
`clockdiag-v9b.sh`, change the fallback static IP and gateway in `wifi_up()` to match your network.

### 6. Flash it
With the clock in Vol+ fastboot:
```
fastboot flash system_a system_a-v9b-diag.bin
fastboot flash vbmeta_a vbmeta_a-v9b.bin
fastboot set_active a
fastboot reboot
```
**Unplug the USB cable as soon as the Lenovo logo shows** (see the safety rules). `boot_a` stays stock.

### 7. Wi-Fi, adb key and the Cast app
The unlock wipes `/data`, and the screen can't be set up normally, so first-time setup goes through the USB
stick. The image runs a `clockcmd.sh` from the stick's root once, as root, and saves its output to
`clockdiag/cmd_out.txt` on the stick. Use [research/usb-stick/clockcmd-example.sh](research/usb-stick/clockcmd-example.sh):
1. Copy it to a FAT32 stick as `clockcmd.sh`.
2. Next to it, put `clockwifi.txt` (line 1: Wi-Fi name, line 2: password) and your PC's adb public key
   as `adbkey.pub` (from `~/.android/adbkey.pub`).
3. Plug the stick into the clock and wait a few minutes.

It disables Google's Cast app (it crash-loops on an unlocked clock), trusts your adb key, turns on adb over
Wi-Fi, and adds your network to Android's saved networks. Then run `adb connect <clock-ip>:5555` from the PC.
Take the stick out afterwards: it holds your Wi-Fi password.

> On the tested clock these parts were done in separate runs, so the combined script hasn't been tested
> as a single run yet. Check `cmd_out.txt` if the clock doesn't join your network.

### 8. Install TECHO5 Panel and add it to Home Assistant
Download the latest APK from [techo5-panel releases](https://github.com/HuskerMinion/techo5-panel/releases),
then:
```
adb install -r techo5-panel-<version>.apk
adb shell pm grant app.techo5.panel android.permission.RECORD_AUDIO
adb shell appops set app.techo5.panel RECORD_AUDIO allow
adb shell appops set app.techo5.panel REQUEST_INSTALL_PACKAGES allow
adb shell appops set app.techo5.panel SYSTEM_ALERT_WINDOW allow
adb shell cmd package set-home-activity app.techo5.panel/.MainActivity
adb shell settings put secure enabled_accessibility_services app.techo5.panel/app.techo5.panel.HomeGuard
adb shell settings put secure accessibility_enabled 1
```
Home Assistant discovers "TECHO5 Panel" through ESPHome. Add it there, assign an Assist pipeline, and pick
a wake word. You can also load your own microWakeWord model, as on other TECHO5 devices. Undo steps are
in [docs/19](docs/19-techo5-panel-and-v9b.md).

## Going back to stock
Flash your backed-up `system_a.bin` and `vbmeta_a.bin` from fastboot. To relock the bootloader, write the
stock `seccfg.bin` back with mtkclient ([docs/05](docs/05-unlock.md)). The AVB unlock from step 4 can't be
undone.

## Hardware

| Item | Value |
|---|---|
| Model | Lenovo Smart Clock, 1st gen, CD-24501F |
| SoC | MediaTek MT8167A, Samsung KMFN60012M eMMC+RAM (1 GB). See [docs/00](docs/00-hardware.md) |
| Display / touch | 480x800 DSI panel (used landscape), FT6336 touch |
| Audio | TDM mic capture, I2S amp (TAS5782M); see [docs/17](docs/17-android-audio-path.md) |
| Wi-Fi / BT | MediaTek MT7668 (SDIO) |
| Stock OS | Android Things 8.1 + Google Assistant (discontinued) |

## Documentation
`docs/` has the detailed engineering notes behind each step, in the order the work was done, including
the dead ends. `research/` has firmware analysis and the image-build helpers. `logs/` has raw command
output.

## Credits
[TECHO5 and TECHO5 Panel](https://github.com/HuskerMinion) (HuskerMinion), [mtkclient](https://github.com/bkerler/mtkclient)
(bkerler), and the XDA community for the AVB unlock.
