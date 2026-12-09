# 05 — Bootloader unlock (seccfg) via mtkclient

**Date:** 2026-12-09, 15:12 ET · **First write to the device.** Approved by Eric beforehand.

## What was written
Only the `seccfg` partition: 512 bytes at the start of it. No other partition was written or erased.

```
python mtk.py da seccfg unlock --noreconnect
```

The clock was still attached in DA mode from the boot1/boot2 read, so mtkclient reused that session
and no Vol+ replug was needed. Log: [`logs/06-unlock.txt`](../logs/06-unlock.txt)

```
XFlashExt - Detected V4 Lockstate
SecCfgV4 - hwtype found: V3
DaHandler - Successfully wrote seccfg.
```

The seccfg hash is encrypted with the SoC's HACC/SEJ engine. mtkclient drives it through the DA,
so no key material was needed.

## Read-back
The partition was then read back into a new file, without touching the stock copy.
Log: [`logs/06-seccfg-readback.txt`](../logs/06-seccfg-readback.txt)

| File | SHA256 |
|---|---|
| `seccfg.bin` (stock, locked) | `7d3acd2eabc0f2798423bf8ab8e58817b925d17414ac74ba7fb97b6aa2e55ccd` |
| `seccfg-unlocked.bin` (after) | `a8cc15b8c137d0c1ab495ea5f3df562f1b09adebf6ee83a6e9e214ee717a3d01` |

Exactly 33 bytes differ, all in the 0x40-byte header:

| Offset | Field | Stock | Unlocked |
|---|---|---|---|
| 0x00 | magic | `MMMM` | `MMMM` |
| 0x04 | seccfg version | 4 | 4 |
| 0x08 | size | 0x3c | 0x3c |
| **0x0C** | **lock_state** | **1 (locked)** | **3 (unlocked)** |
| 0x10 | critical_lock_state | 1 | 1 |
| 0x18 | end magic | `EEEE` | `EEEE` |
| **0x1C–0x3B** | **encrypted SHA-256 of header** | old | new |

## First boot after unlock
Eric booted it normally on the power adapter:
- Stock Google UI. No orange-state or other warning was visible.
- The device name "Office clock" and Wi-Fi survived.
- It showed **"Link account – Open the Google Home app and link your account"**. The Google account
  link was dropped, consistent with a user-data/account reset on the lock-state change.

## Confirmation: fastboot (read-only), 15:17 ET
Eric did a Vol+ boot over USB and LK fastboot came up (serial `<serial>`). Compared with
[02-fastboot-getvar.md](02-fastboot-getvar.md), only three lines changed:

| var | before | after |
|---|---|---|
| `unlocked` | no | **yes** |
| `secure` | yes | **no** |
| `warranty` | yes | **no** |

Everything else matches: slots, partition table, `version-bootloader: 28a9690f0a13`, current slot b.
Full output: [`logs/07-getvar-all-unlocked.txt`](../logs/07-getvar-all-unlocked.txt)

LK now reports unlocked, so from here `fastboot flash` / `fastboot boot` should be accepted.
None has been run.

## Undo
Restore the stock seccfg from the backup (any of the three verified copies: C:, D:, USB stick E:):

```
python mtk.py w seccfg ..\lenovo-smart-clock-backup\seccfg.bin --noreconnect
```

## Backup copies (verified 15:16 ET)
`lenovo-smart-clock-backup` exists in three places, each checked file by file against its
`SHA256SUMS.txt` (34 entries, now including `seccfg-unlocked.bin`):
- `C:\Users\<user>\Claude projects\lenovo-smart-clock-backup\`
- `D:\lenovo-smart-clock-backup\`
- USB stick `E:\lenovo-smart-clock-backup\` (FAT32, "USB DISK")
