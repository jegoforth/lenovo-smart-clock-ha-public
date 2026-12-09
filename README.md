# Lenovo Smart Clock → Home Assistant satellite

Goal: repurpose a **Lenovo Smart Clock (1st gen, CD-24501F)** as a local Home Assistant
voice satellite / display. The approach follows [techo5](https://github.com/HuskerMinion/techo5)
and [techo5-dot](https://github.com/HuskerMinion/techo5-dot), which did the same for Echo devices.

**Status: research / identification. Nothing has been flashed.**

## Hardware

| Item | Value |
|---|---|
| Model | Lenovo Smart Clock, 1st gen, CD-24501F |
| SoC | MediaTek MT8167A (believed; to be confirmed) |
| Stock OS | Android Things + Google Assistant (Smart Display platform, discontinued) |
| Ports | micro-USB / USB-A on the back (TBD which carries data) |

## Progress log

| # | Date | Step | Doc |
|---|---|---|---|
| 1 | 2026-12-09 | Boot to fastboot with Vol+ and identify the USB mode | [docs/01-identification.md](docs/01-identification.md) |

## Safety rules for this project

- Back up everything that can be read before writing anything.
- Read-only queries first (`fastboot getvar`, `adb shell getprop`).
- Never `oem unlock`, `flash` or `erase` without a written plan and a working backup.
