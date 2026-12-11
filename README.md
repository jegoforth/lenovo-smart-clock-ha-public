# Lenovo Smart Clock → Home Assistant satellite

Goal: repurpose a **Lenovo Smart Clock (1st gen, CD-24501F)** as a local Home Assistant
voice satellite / display. The approach follows [techo5](https://github.com/HuskerMinion/techo5)
and [techo5-dot](https://github.com/HuskerMinion/techo5-dot), which did the same for Echo devices.

**Status (2026-12-11): working HA voice satellite on modified Android.** AVB is permanently unlocked;
slot A runs a modified Android 8.1 system (rebuilt dm-verity hashtree, permissive SELinux, adb over
Wi-Fi) with the [Ava](https://github.com/brownard/Ava) ESPHome-protocol satellite app, added to Home
Assistant and confirmed working (wake word, mics, speaker, TTS). This is an interim stepping stone:
the goal remains a TECHO5-style native Linux build (Alpine + native satellite daemon).

## Hardware

| Item | Value |
|---|---|
| Model | Lenovo Smart Clock, 1st gen, CD-24501F |
| SoC | MediaTek MT8167A (from FCC photos), Samsung KMFN60012M eMMC+RAM. See [docs/00-hardware.md](docs/00-hardware.md) |
| Stock OS | Android Things + Google Assistant (Smart Display platform, discontinued) |
| Ports | Rear USB-A on the I/O daughterboard, carries USB data (fastboot) |

## Progress log

| # | Date | Step | Doc |
|---|---|---|---|
| 0 | 2026-12-09 | Hardware notes from FCC internal photos | [docs/00-hardware.md](docs/00-hardware.md) |
| 1 | 2026-12-09 | Boot to fastboot with Vol+ and identify the USB mode | [docs/01-identification.md](docs/01-identification.md) |
| 2 | 2026-12-09 | Bind the fastboot driver, run `getvar all`: locked, secure, A/B, product mt8167s | [docs/02-fastboot-getvar.md](docs/02-fastboot-getvar.md) |
| 3 | 2026-12-09 | Research: MT8167 unlock path via mtkclient (as on the Xiaomi X04G) | [docs/03-research-unlock-path.md](docs/03-research-unlock-path.md) |
| 4 | 2026-12-09 | Full read-only backup (29 partitions, 2.28 GB, --noreconnect); SBC bypassed in RAM | [docs/04-backup.md](docs/04-backup.md) |
| 5 | 2026-12-09 | Bootloader unlocked: mtkclient wrote seccfg only (lock_state 1→3); fastboot: unlocked yes / secure no; account link dropped | [docs/05-unlock.md](docs/05-unlock.md) |
| 6 | 2026-12-09 | Root prep: analyzed boot_b/DTB, built Magisk v26.1 patched boot_b (USB-adb, no net shell); LK has no `fastboot boot` | [docs/06-root-prep.md](docs/06-root-prep.md) |
| 7 | 2026-12-09 | Flashed Magisk boot_b: boots fine but no ADB — 8.1 is pre-2SI, boot ramdisk runs only in recovery | [docs/07-root-flash.md](docs/07-root-flash.md) |
| 8 | 2026-12-09 | Offline firmware analysis + Linux-port plan: MT8167, FT6336U touch, TAS5782M, MT7668 wifi; TECHO5 echod reuse | [docs/08-firmware-analysis.md](docs/08-firmware-analysis.md) |
| 12 | 2026-12-09 | AVB-disable worked; device-mode DTB edit (removed otg-enable) killed the USB port; recovered to stock slot A; retry with stock-USB recovery image | [docs/12-devmode-boot-and-recovery.md](docs/12-devmode-boot-and-recovery.md) |
| 11 | 2026-12-09 | USB port drives VBUS in host mode (the back-feed) + slot B unbootable = AVB failure; unified DTB-peripheral + vbmeta-disable plan | [docs/11-usb-mode-and-slotb.md](docs/11-usb-mode-and-slotb.md) |
| 10 | 2026-12-09 | Recovery-ADB test blocked: slot B marked unbootable (fell back to A); **USB VBUS back-feed hazard** w/ adapter+A-to-A cable | [docs/10-recovery-adb.md](docs/10-recovery-adb.md) |
| 9 | 2026-12-09 | Phase 1 plan: recovery-mode adb shell over USB (stock kernel); test image built, not flashed | [docs/09-phase1-plan.md](docs/09-phase1-plan.md) |
| 13 | 2026-12-10 | No-UART options; ADB over Wi-Fi recommended | [docs/13-no-uart-options.md](docs/13-no-uart-options.md) |
| 14 | 2026-12-10 | net-adb v1/v2 flashed; adbd TCP not up | [docs/14-netadb-flash-v1-v2-and-v3-plan.md](docs/14-netadb-flash-v1-v2-and-v3-plan.md) |
| 15 | 2026-12-10/11 | AVB at-vboot unlock (permanent); debug-v2 hang = unsupported `root=PARTLABEL`; v3 fixes it | [docs/15-avb-unlock-and-boot-a-debug.md](docs/15-avb-unlock-and-boot-a-debug.md) |
| 16 | 2026-12-11 | Real blocker: dm-verity hashtree; rebuilt it (v4–v8); full Android boot, Wi-Fi, root + adb; hardware survey | [docs/16-verity-hashtree-v4-v8-network.md](docs/16-verity-hashtree-v4-v8-network.md) |
| 17 | 2026-12-11 | Ava v0.6.2 installed, added to HA as ESPHome satellite; voice pipeline confirmed end to end | (this README; audio-path capture in docs/17, TECHO5 port plan in docs/18 — in progress) |

## Safety rules for this project

- Back up everything that can be read before writing anything.
- Read-only queries first (`fastboot getvar`, `adb shell getprop`).
- Never `oem unlock`, `flash` or `erase` without a written plan and a working backup.

- Any edit to `system_a` needs the dm-verity hashtree rebuilt and the new root hash put in `vbmeta_a` (see docs/16).
- Never have wall power and the A-to-A USB cable connected while Linux/Android is running (VBUS back-feed).
