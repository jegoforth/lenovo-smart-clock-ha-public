# Lenovo Smart Clock → Home Assistant voice satellite (TECHO5 on Linux)

Turn a **Lenovo Smart Clock (1st gen, CD-24501F)** into a local Home Assistant voice satellite with its
own touch screen. Android is gone: the clock boots a small Alpine Linux image running
[TECHO5](https://github.com/HuskerMinion/techo5)'s daemon, the same one that runs on converted Echo Shows,
Echo Dots and the Lenovo ThinkSmart View. Home Assistant sees it as an ESPHome device with a wake word,
both microphones, the speaker, timers, media and TECHO5's clock face and screens.

> **Read this first.** This is an advanced, at-your-own-risk hack, tested on one clock so far. It
> permanently unlocks the clock's verified boot, wipes its user data, and Google Assistant and Cast stop
> working. The Linux image is built by hand from your own backup (there is no installer or download yet),
> so you need to be comfortable with a Linux shell, fastboot and mtkclient. Keep the full backup from
> step 2: it is the only way back to stock.

## What works

| | Native Linux (current) | Android + TECHO5 Panel (stepping stone) |
|---|---|---|
| Wake word, voice replies, timers, announcements | ✓ (on-device microWakeWord) | ✓ |
| Barge-in (interrupt a reply with the wake word) | ✓ (WebRTC echo canceller) | not tested |
| Screen and touch (TECHO5 clock face, voice states, quick panel) | ✓ | ✓ (Panel app) |
| Vol+, Vol−, back microphone switch (hardware mute) | ✓ | not tested |
| Wi-Fi 2.4 and 5 GHz | ✓ (TECHO5's "Prefer 5 GHz") | ✓ |
| Boot to clock face | about 7 s | about a minute |
| Survives power cycles, keeps its Home Assistant pairing | ✓ | ✓ |
| Light sensor (auto brightness), Bluetooth | not yet | not tested |
| Over-the-air updates from TECHO5 releases | not yet (the clock's build is not an official TECHO5 board) | ✓ (Panel app) |

## What you need

- A Lenovo Smart Clock, **1st gen** (MediaTek MT8167). Other models (Smart Clock 2, Smart Clock
  Essential) haven't been tested.
- A **USB-A to USB-A** cable for the clock's rear USB port, and a small FAT32 USB stick.
- A PC with Python 3, [mtkclient](https://github.com/bkerler/mtkclient) and Android platform tools
  (`adb`, `fastboot`), about 3 GB free for the backup. The Linux image is built on Linux (WSL works),
  with Go, an `arm-linux-gnueabihf-gcc` cross compiler, `e2fsprogs` and `qemu-user-static`.
- Home Assistant with the ESPHome integration and an Assist pipeline (wake word, speech-to-text, TTS).

## ⚠️ Safety rules

- **Never have the clock on wall power and the A-to-A cable connected while Android or Linux is
  running.** Once the kernel boots, the clock's USB port drives 5 V (host mode) and can back-feed your
  PC's port. Use the cable only for BROM/fastboot, and unplug it as soon as the Lenovo logo appears.
  Details: [docs/10](docs/10-recovery-adb.md), [docs/11](docs/11-usb-mode-and-slotb.md).
- Back up everything before writing anything, and check the backup's hashes.
- Write only `system_a` and `vbmeta_a`. Leave `boot_a`, slot B and all bootloader partitions stock, so Vol+
  fastboot and BROM always remain as a way back.
- Any change to `system_a` needs its dm-verity hash tree rebuilt and the new root hash written into
  `vbmeta_a`, or the clock resets in a loop ([docs/16](docs/16-verity-hashtree-v4-v8-network.md)).

## Part 1: unlock, back up, and get Android under your control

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

### 5. Build and flash the modified Android image (v9b)
Lenovo's firmware isn't redistributable, so every image here is built from your own `system_a` and
`vbmeta_a` backup. The v9b image removes `avb` from the fstab, sets SELinux to permissive, and adds a
small boot service ([research/v9/clockdiag-v9b.sh](research/v9/clockdiag-v9b.sh)) that turns on adb over
Wi-Fi and runs a `clockcmd.sh` from a USB stick once. Its dm-verity hash tree is rebuilt
([hashtree.py](research/v4-v8-tools/hashtree.py)) and the new root hash patched into `vbmeta_a`
([patchvb2.py](research/v9/patchvb2.py)). How each piece was built and checked:
[docs/16](docs/16-verity-hashtree-v4-v8-network.md) and [docs/19](docs/19-techo5-panel-and-v9b.md).
Before you use `clockdiag-v9b.sh`, set the fallback static IP and gateway in `wifi_up()` for your network.

Flash it from Vol+ fastboot, and **unplug the USB cable as soon as the Lenovo logo shows**:
```
fastboot flash system_a system_a-v9b-diag.bin
fastboot flash vbmeta_a vbmeta_a-v9b.bin
fastboot set_active a
fastboot reboot
```

### 6. Wi-Fi, adb and the Cast app (USB stick)
The unlock wipes `/data`, and the screen can't be set up normally, so first-time setup goes through a
FAT32 stick with [research/usb-stick/clockcmd-example.sh](research/usb-stick/clockcmd-example.sh) saved as
`clockcmd.sh`, a `clockwifi.txt` (line 1: Wi-Fi name, line 2: password) and your PC's `adbkey.pub`. Plug it
in and wait a few minutes; the output lands in `clockdiag/cmd_out.txt` on the stick. It disables Google's
Cast app (it crash-loops on an unlocked clock), trusts your adb key and saves your network in Android.
Then `adb connect <clock-ip>:5555`. Take the stick out afterwards: it holds your Wi-Fi password.

### 7. TECHO5 Panel (optional, but recommended once)
[TECHO5 Panel](https://github.com/HuskerMinion/techo5-panel) on Android already makes the clock a working
satellite, and it is a good check that the hardware is fine before going further. Install steps and the
`adb` permission grants: [docs/19](docs/19-techo5-panel-and-v9b.md). The Linux image in part 2 takes
its wake word models from the Panel's files on first boot (and Wi-Fi from Android's saved network),
which is the path that has been tested.

## Part 2: native Linux (TECHO5 on Alpine)

The Linux image keeps Lenovo's stock kernel (`boot_a` is untouched) and replaces only the contents of
`system_a` with an Alpine Linux 3.25 root and TECHO5's daemon. Userdata stays as it is: Linux writes only a
`techo5-linux` folder on it, so the Android image from part 1 still boots if you flash it back. How it
came together: [docs/21](docs/21-v10-native-linux-test.md) to [docs/31](docs/31-wifi-5ghz.md).

### 8. Build TECHO5's daemon for the clock
The clock is a board called `sparrow` (its Android Things codename) in TECHO5's Show build, added by a
patch of four commits on TECHO5 `d54c80b`:
```
git clone https://github.com/HuskerMinion/techo5 && cd techo5
git checkout -b sparrow d54c80b
git am /path/to/this-repo/research/v23/echod-sparrow.patch
cd echod && GOOS=linux GOARCH=arm GOARM=7 CGO_ENABLED=0 go build -o ../bin/echod ./cmd/echod
```
Then build TECHO5's echo-cancelling helper, `techo5-aec`, against Alpine's WebRTC audio processing:
[research/v24/build-aec-helper.sh](research/v24/build-aec-helper.sh) (an armv7 Alpine root run under QEMU).

### 9. Pull the amplifier and microphone setup from your own clock
The kernel never sets up the TAS5805M amplifier or the microphone ADC; Lenovo's OEM app does, with about
1,700 I2C writes. Those tables are Lenovo's data, so you extract them from your own clock
([docs/24](docs/24-speaker-amp-and-mic-adc.md)):
```
adb pull /oem/app/com.google.android.things.sparrow.oem/app.apk && unzip app.apk classes.dex
dexdump -d classes.dex > dex.txt      # keep the ...oemcustom/Lenovo; class
python3 research/v17/extract-oem-i2c-tables.py dex.txt tables.json
python3 research/v17/tables-to-bin.py tables.json scratch/v25b   # amp_hiz.bin, amp_init.bin, mic_init.bin
```
`tables-to-bin.py` should report 11, 1666 and 46 writes.

### 10. Build the system image
[research/v25/b25.sh](research/v25/b25.sh) builds it (as root, on Linux). It downloads and checks the
Alpine minirootfs, installs `dropbear`, `wpa_supplicant`, `iw` and the WebRTC library with Alpine's own
signed packages, copies the Wi-Fi driver and firmware out of your backup's `system_a` and `vendor_a`,
and makes an ext4 file system with `system_a`'s exact geometry. Before running it, put these in its
scratch folder (`SCRATCH/v25b`), and set `BACKUP` to your backup folder:

- [research/v25/init](research/v25/init) (the boot script), [wifi-keeper.sh](research/v25/wifi-keeper.sh),
  [research/v19/sparrow.script](research/v19/sparrow.script), [research/v17/i2cseq.c](research/v17/i2cseq.c),
  [research/v11/rebootto.c](research/v11/rebootto.c) and the three `.bin` files from step 9;
- `authorized_keys` with **your own** SSH public key (SSH is key-only and always on in this image);
- the `echod` and `techo5-aec` binaries from step 8 (edit the two paths in `b25.sh`), and static
  `tinyplay`/`tinymix` (tinyalsa 1.1.1) for the boot chime;
- your v9b `system_a` image from step 5, which the new file system is written into.

The init script sets the Wi-Fi country to `US` (needed for 5 GHz); change it if you live elsewhere.
Then rebuild the hash tree and patch `vbmeta_a` as in step 5: check with
[vbinfo.py](research/v4-v8-tools/vbinfo.py) that your `vbmeta_a`'s salt and sizes match the ones in
`hashtree.py` (they come from the tested clock's firmware).

### 11. Flash and first boot
Flash `system_a` and `vbmeta_a` from Vol+ fastboot as in step 5, and unplug the cable at the Lenovo logo.
On first boot you should get one quiet chime (amp and microphones set up), TECHO5's logo a few seconds
later, then its clock face. Wi-Fi comes from Android's saved network, or from `clockwifi.txt` on a USB
stick if one is plugged in.

Home Assistant discovers the clock as **"Smart Clock XXXXXX"** (the end of its Wi-Fi MAC) through ESPHome.
Add it, pick an Assist pipeline and a wake word, and turn on **Prefer 5 GHz** if you want it. Everything
else is configured like any TECHO5 device: see TECHO5's [setup guide](https://github.com/HuskerMinion/techo5/blob/main/docs/setup.md).

## Going back
- **To Android:** flash the v9b `system_a`/`vbmeta_a` from step 5 again; TECHO5 Panel and its settings are
  still there.
- **To stock:** flash your backed-up `system_a.bin` and `vbmeta_a.bin`. To relock the bootloader, write
  the stock `seccfg.bin` back with mtkclient ([docs/05](docs/05-unlock.md)). The AVB unlock from step 4
  can't be undone.

## Hardware

| Item | Value |
|---|---|
| Model | Lenovo Smart Clock, 1st gen, CD-24501F (Android Things codename `sparrow`) |
| SoC | MediaTek MT8167A, Samsung KMFN60012M eMMC+RAM (1 GB). See [docs/00](docs/00-hardware.md) |
| Kernel | Lenovo's stock 4.4.95 (32-bit ARM userspace) |
| Display / touch | 480x800 ST7701S DSI panel (used landscape) through `mtk_disp_mgr` and ION buffers ([docs/28](docs/28-screen-under-linux.md)), `mtk-tpd` touch |
| Audio | TI TAS5805M amp (I2C 2, 0x2c) and TI TLV320 mic ADC (I2C 1, 0x1b), both set up from user space ([docs/24](docs/24-speaker-amp-and-mic-adc.md)) |
| Wi-Fi / BT | MediaTek MT7668 (SDIO), Lenovo's vendor driver ([docs/31](docs/31-wifi-5ghz.md)) |
| Stock OS | Android Things 8.1 + Google Assistant (discontinued) |

## Help wanted: a second tester
TECHO5 update slots for the clock (automatic updates with rollback) work on one clock and need a second
tester with their own 1st gen clock before they go upstream: [docs/34](docs/34-second-tester.md).

## Documentation
`docs/` has the engineering notes behind each step, in the order the work was done, including the dead
ends. `research/` has the firmware analysis, each test image's build and boot scripts (`v9` to `v25`) and
the TECHO5 patch. `logs/` has raw command output.

## License
The scripts, patches and notes in this repository are under the [MIT license](LICENSE). The TECHO5 patch
in `research/` modifies TECHO5, which is MIT-licensed by its contributors and includes code from EchoLocal
(see TECHO5's `NOTICE`). Nothing from Lenovo's or Google's firmware is included: the images are built from
your own clock's backup.

## Credits
- [TECHO5](https://github.com/HuskerMinion/techo5) and [TECHO5 Panel](https://github.com/HuskerMinion/techo5-panel)
  (HuskerMinion and contributors): the daemon, screen, echo canceller and Wi-Fi band keeper this build runs,
  and the board model the clock's port follows. TECHO5 is built on
  [EchoLocal](https://github.com/ygelfand/echolocal) (Yuri Gelfand).
- [mtkclient](https://github.com/bkerler/mtkclient) (bkerler) for BROM access, backup and the bootloader unlock.
- The XDA community for the clock's AVB unlock, firmware and kernel source thread.
- [Alpine Linux](https://alpinelinux.org/) and the WebRTC audio processing library.
