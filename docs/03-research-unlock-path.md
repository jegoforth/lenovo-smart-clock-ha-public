# 03: Research on an unlock path (2026-12-09)

This step was research only; nothing was done to the device. These findings come from the
public write-ups linked below and **have not been checked on this unit yet**.

## Closest relative: Xiaomi Mi Smart Clock (X04G)
- Research repo: <https://github.com/Informatic/xiaomi-x04g-research>
- XDA thread: <https://xdaforums.com/t/unlocking-the-xiaomi-mi-smart-clock.4576091/>
- Same SoC (MT8167A), same platform (Android Things + Google Assistant clock).

### How the X04G was unlocked
1. Holding **Vol+** during boot exposes the MediaTek **BootROM** as USB `0e8d:0003` (ACM)
   for about 5 seconds, then the device continues to LK fastboot. **No test point needed.**
2. `mtk rl <dir>`: full read-only eMMC dump (the backup).
3. `mtk da seccfg unlock`: unlock via MediaTek's seccfg.
4. Patch `boot` with Magisk (`magiskboot`), then `mtk w boot new-boot.img`.
5. Result: an ADB shell.

Notes from that write-up:
- LK fastboot and fastbootd reject unsigned images, so the official fastboot path is out.
- userdata uses file-based encryption (FBE).
- The author thinks it is hard to brick once you have a dump, because Vol+ always reaches BROM
  and mtkclient can restore the dump.

## Why this probably applies to the Lenovo
Our clock also falls through to LK fastboot when Vol+ is held at power-on (step 01). So it most
likely passes through BROM first, the same way. We didn't notice a `0E8D:0003` device because
it only lasts a few seconds and Windows had no driver for it.

## Differences to watch on the Lenovo
- **A/B slots** (currently on slot **b**): patch and flash the boot image of the active slot.
- Separate `system` / `vendor` / `oem` partitions instead of a `super` partition.
- `seccfg` is present (256 KiB), as expected for the mtkclient unlock.

## Proposed next step (needs Eric's OK)
1. Install **mtkclient** (Python) on the dev PC.
2. Install a USB driver for `0E8D:0003` (UsbDk or libusb-win32). Needs admin.
3. With Vol+ held at power-on, run only read-only commands:
   - `mtk printgpt`
   - `mtk rl <backup-dir>`: full read-only backup of every partition
4. Store the backup in two places and checksum it.

**No `seccfg unlock` and no writes until the backup has been checked.**
