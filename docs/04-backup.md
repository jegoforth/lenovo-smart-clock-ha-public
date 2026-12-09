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
  reach it. Captured separately via `--parttype boot1` (see below / step 05).

## Storage (not in git)
`C:\Users\<user>\Claude projects\lenovo-smart-clock-backup\` — 2.28 GB, with `SHA256SUMS.txt`.
The raw images are **gitignored**; only docs and text logs are committed. Keep a second copy of
this folder elsewhere before any unlock or write.

Raw run log: [`logs/04-backup.txt`](../logs/04-backup.txt)

## Next
- Short follow-up connection: `--parttype boot1` (and boot2) to capture the preloader / HW boot
  areas, completing the restore set.
- Then research the unlock decision (`mtk da seccfg unlock`) — **not** to be run until the backup
  is duplicated off this PC and Eric approves.
