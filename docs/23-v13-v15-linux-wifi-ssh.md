# 23. v13–v15: native Linux joins Wi-Fi and accepts SSH (2026-12-11)

Same test loop as docs/22 (auto-fastboot after 240 s, log read from `/proc/last_kmsg` or the stick).

| Run | Result | Fix that followed |
|---|---|---|
| v13 | Self-fastboot OK. The 64 KB RAM log was overrun by the process list, so the step log was lost. `tinymix` printed "unknown command". | Smaller dump with the step log printed last; `tinymix ... set NAME VALUE` |
| v14 | **USB stick mounted under Linux** 5 s after boot (binding a configfs gadget to `musb-hdrc` is what starts host mode). `vendor_a` and `userdata` mounted read-only, Wi-Fi credentials found. `wpa_supplicant` quit: this Alpine build has no `-f`. `udhcpc -t 60` blocked `/init` for 3 minutes; the self-reboot then hung, probably on the mounted stick. | run `wpa_supplicant` in the background with `-d`; `udhcpc -t 5 -T 3 -A 5` in the background; unmount the stick before `rebootto` |
| v15 | **Joined Wi-Fi with Android's saved network, DHCP lease, internet reachable, SSH (key only) up** 42 s after power-on, signal -38 dBm. | — |

## Sound under Linux
- This `tinymix` (version 2.0 from tinyalsa 1.1.1) mis-parses `-D 0`: `tinymix -D 0 set NAME VALUE` returns 0 and changes
  nothing. **Use `tinymix set NAME VALUE`** (card 0 is the default).
- After Android's 34 initial mixer settings plus `O03 I05`/`O04 I06` = 1, playback on hw:0,4 runs cleanly
  (no "no backend DAIs" error, DL1 trigger start/stop) — but the speaker stays **silent**, even at -3 dBFS.
- The audio HAL (`audio.primary.mt8167.so`) has no GPIO or sysfs strings, and the sound node's pinctrl is only
  `audiodefault`. The amplifier-enable source is still unknown. Next: compare debugfs pin/GPIO state on Android
  (root via the stick script) with Linux, and try raw `tinyplay` under Android with the same switches.

## Notes
- After boot the stick has to stay in the clock for the 20 s window, or `/init` reads Wi-Fi details from userdata (both work).
- Never connect the PC cable while Linux runs; power off first, then Vol+ with the cable.
