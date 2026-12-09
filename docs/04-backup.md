# 04: Full read-only backup via mtkclient (2026-12-09)

## Outcome
**All 29 GPT partitions dumped successfully, both A/B slots, 2.28 GB, no errors.**
Strictly read-only — nothing was written to the clock.

## Tooling and drivers
- mtkclient (github.com/bkerler/mtkclient, commit `f591dcf`), in a venv under
  `lenovo-smart-clock-tools\` (outside the repo).
- **UsbDk 1.0.22** (daynix/UsbDk, signed by Red Hat) for the BROM USB link. Installed with admin.
- The clock drops into MediaTek **BROM** (USB `0E8D:0003`) for a few seconds when Vol+ is held at
  power-on, exactly as on the Xiaomi X04G. No test point, no teardown.

## Connection (repeatable)
1. Start `mtk.py rl <dir> ...` so it waits.
2. Unplug power + USB so the clock is fully off.
3. Hold Vol+, plug the USB-A cable in **last**, keep holding ~8-10 s.
4. mtkclient catches BROM, runs the **Kamakiri** exploit, and bypasses secure boot **in RAM only**
   (patches hash_check / get_vfy_policy / SBC in the downloaded DA). Nothing permanent is changed;
   a normal boot is unaffected.

### Target security (from the BROM handshake)
| | |
|---|---|
| HW code | `0x8167` |
| Target config | `0xe5` |
| SBC (secure boot) | **enabled** |
| DAA | **enabled** |
| SLA | disabled |
| Root cert required | yes |
| eMMC ID / CID | `H8G4a2` / `<emmc-cid>` |
| eMMC USER size | `0x1d2000000` (~7.8 GB) |
| eMMC boot1 / boot2 | 4 MB each |

## The high-speed-reconnect problem and the fix
mtkclient's xflash DA, after loading, tries to switch the USB link to high speed
("Reconnecting to stage2 with higher speed"). On this PC + UsbDk + the clock's USB-A-to-USB-A
link, that reconnect **hung every time** (three attempts, both a rear USB 3 port and a front
USB 2 port — not port-dependent). The process got stuck in a USB kernel wait.

**Fix:** `--noreconnect` (mtkclient option) skips the high-speed switch and keeps reading over the
already-working full-speed link (~0.63 MB/s). Slower but completely reliable. The firmware set
(~2.3 GB) took about 60 minutes.

## What was captured
`mtk.py rl <backupdir> --skip userdata --noreconnect`

Partitions (A/B where slotted): proinfo, nvram, misc, kb, dkb, seccfg, para, frp, metadata, logo,
lk_a/b, tee_a/b, boot_a/b, system_a/b (512 MB each), vbmeta_a/b, vendor_a/b, oem_bootloader_a/b,
factory, factory_bootloader, oem_a/b (500 MB each). Plus the GPT (`gpt.bin`).

`system_a`≠`system_b`, `boot_a`≠`boot_b`, `oem_a`≠`oem_b` (slots differ, current slot is b).
`lk_a`=`lk_b`, `tee_a`=`tee_b`, `oem_bootloader_a`=`oem_bootloader_b`, `kb`=`dkb`.

### Deliberately skipped
- **userdata** (~5 GB): file-based-encrypted user storage. Useless for a stock restore and slow to
  pull over the full-speed link. Can be dumped later if wanted.
- **preloader**: it lives in the eMMC hardware boot area, not the user partitions, so `rl` does not
  reach it. Captured separately via `--parttype boot1` / `boot2` (see *eMMC boot areas* below).

## eMMC boot areas (preloader) — captured 2026-12-09 15:06 ET

```
python mtk.py rf ..\lenovo-smart-clock-backup\boot1.bin --parttype boot1 --noreconnect
python mtk.py rf ..\lenovo-smart-clock-backup\boot2.bin --parttype boot2 --noreconnect
```

| File | Size | SHA256 | Contents |
|---|---|---|---|
| `boot1.bin` | 4 194 304 | `15fd960f76e8b7878abf8ad1b029205a795cb250105096c76b4fcb2b8a4410b0` | Preloader: `EMMC_BOOT` → `BRLYT` → `FILE_INFO` header, ~150 KB of non-zero data |
| `boot2.bin` | 4 194 304 | `bb9f8df61474d25e71fa00722318cd387396ca1736605e1248821cc0de3d3af8` | All zeros (normal; MediaTek boots from boot1 only) |

Both hashes are appended to `SHA256SUMS.txt`. Read-only: the "patched" lines in the log refer to
mtkclient's own DA loader in RAM, not the eMMC.

**Gotcha.** The first attempt (14:35) looped on `Preloader - Handshake failed, retrying...` for
~30 min (log: [`logs/05-boot1-attempt1-handshake-loop.txt`](../logs/05-boot1-attempt1-handshake-loop.txt)).
The clock was still sitting in the state left by the earlier session, so the BROM handshake never
completed. Fix: kill mtkclient, start it fresh, then do a full Vol+ replug (power + USB out, hold
Vol+, USB in last, hold ~10 s). The clean run went BROM → Kamakiri → DA in seconds and read 4 MB at
~620 KB/s. boot2 was read immediately after over the still-open DA session (no replug needed).

Logs: [`logs/05-boot1.txt`](../logs/05-boot1.txt), [`logs/05-boot2.txt`](../logs/05-boot2.txt)

## Storage (not in git)
`C:\Users\<user>\Claude projects\lenovo-smart-clock-backup\` — 2.28 GB, with `SHA256SUMS.txt`.
The raw images are **gitignored**; only docs and text logs are committed. Keep a second copy of
this folder elsewhere before any unlock or write.

Raw run log: [`logs/04-backup.txt`](../logs/04-backup.txt)

## Next
- ~~Capture boot1/boot2~~ — done, restore set complete (29 partitions + GPT + boot1 + boot2).
- Then research the unlock decision (`mtk da seccfg unlock`) — **not** to be run until the backup
  is duplicated off this PC and Eric approves.
