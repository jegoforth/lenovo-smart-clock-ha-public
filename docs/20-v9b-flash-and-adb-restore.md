# 20: v9b flashed, root shell gone, adb over Wi-Fi restored (2026-12-11)

## Flash
With Eric's OK and the clock in fastboot (Vol+), at 15:17 UTC:
```
fastboot flash system_a system_a-v9b-diag.bin   # sha256 036c1a11a152e459e75d95974de85f3a4760226cfa29d28564a6ef5f066b483b
fastboot flash vbmeta_a vbmeta_a-v9b.bin        # sha256 8c2ea176b074027f6c26131972705f492aee851b96b6dec3ffbfe7ebf3e7864d
fastboot set_active a
fastboot reboot-bootloader                      # slot a: retry 7, unbootable no
fastboot reboot
```
The "Fetching super ... unknown command" lines fastboot prints are its own probe for dynamic
partitions; this bootloader doesn't have them, and the writes report OKAY.

## Result
- Booted first time. TECHO5 Panel came back as the home screen and reconnected to Home Assistant at
  15:19 UTC, with the custom wake word ("Hey Elspeth", added through the setup page) still selected.
- **TCP 2323 (unauthenticated root shell) is closed.** Open: 6053 (ESPHome API), 8928, 8181 (Panel).
- adb over Wi-Fi (5555) did **not** come back: it had been switched on by hand through the old root
  shell, not persistently, and v9b only enables it in its Wi-Fi fallback (which does not run when the
  framework brings Wi-Fi up). Lesson: anything set through a temporary shell must be made persistent
  before that shell is removed.

## adb restored without a flash
v9b still runs `clockcmd.sh` once from a FAT USB stick in the clock's USB-A port (when the stick has
no `clockdiag/cmd_out.txt`). The stick's old output was moved into a dated folder and
[research/v9/clockcmd-adb.sh](../research/v9/clockcmd-adb.sh) was put at its root:
`setprop persist.adb.tcp.port 5555`, then restart adbd. Ten seconds after the stick went in, port
5555 was open, and `adb connect <clock-ip>:5555` works again (shell uid, only the already-trusted PC
key). The property is persistent, so it survives reboots.

## Remaining development hooks in v9b
- adb on 5555 (key-authenticated).
- The USB-stick command hook (needs physical access).
- Log snapshots in /data/clockdiag (every 15 s for 10 minutes after boot, then every 5 minutes).
These go away with the native TECHO5 image (docs/18, stage B).
