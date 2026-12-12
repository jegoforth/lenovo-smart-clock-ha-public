# 26. TECHO5's daemon on native Linux: a working voice satellite (2026-12-11)

v18 is v17 (Wi-Fi, SSH, amp and mic ADC set up over I2C) with TECHO5's `echod` added and the timed
reboot to fastboot taken out, so the clock stays on Linux for development over SSH.
`/data` is a tmpfs on this image; nothing is written to the eMMC.

## The port: `-tags dot,donut,sparrow`
TECHO5 has no build for the clock. Its Echo Dot 3rd gen (donut) build is the closest: an MT8516, the
MT8167's sibling, with the same AFE and the same card layout (`TDM_Capture` hw:0,1, `DL1_AWB_Record`
hw:0,3, DL1 playback). Run unchanged on the clock it started, but the speaker failed to open
(`prepare: invalid argument`, the Dot 3's 96 kHz format), the capture opened at the Dot 3's
16 kHz × 4 channels and read garbage, it ran as an Echo Dot 2 (there is no idme), and the API
service did not start (no factory MAC).

[research/v18/echod-sparrow.patch](../research/v18/echod-sparrow.patch) (against TECHO5 `d54c80b`) adds
a `sparrow` tag on top of `dot,donut`:

| Area | Clock (sparrow) |
|---|---|
| Board | `layout/board_sparrow.go`: "Lenovo Smart Clock (sparrow)", default name "Smart Clock"; `Donut()` is true so the Dot 3's paths apply |
| MAC | `wlan0`'s address where idme has none |
| Speaker | `paths_sparrow.go`: hw:0,4 (DL1), 48 kHz in 32-bit containers (S24_LE; the 48 KB ring stays out of the AFE's 36 KB SRAM), O03/O04 ← I05/I06 over I2S, no jack, no Fire OS tuning, `hwTrimDB = -10` (the TAS5805M's Lenovo init is loud: volume 15/30 was "8 out of 10" untrimmed) |
| Mics | `device_sparrow.go`: 2 mics on hw:0,1 at 48 kHz S32 (decimated by 3 to 16 kHz), reference hw:0,3 where it opens (it doesn't yet: `prepare: invalid argument`), software reference otherwise |
| Updates | `archSuffix = "-sparrow"`: no release carries it, so the updater offers nothing |
| Tests | the Dot 3's test files are excluded from the sparrow build |

The amplifier and the mic ADC are still set up by the image's `/init` (docs/24, docs/25) before echod starts.

## Result
- echod ran on the clock and advertised over mDNS; Home Assistant discovered it and it was added as a new
  ESPHome device ("Smart Clock …"), separate from the Panel's.
- Wake word models were copied from the Panel's files on userdata; Hey Elspeth was selected in HA.
- First turn: woke, `heard "What time is it?"`, HA replied, but fetching the reply failed: no DNS (the
  read-only root has no writable `/etc/resolv.conf`). Bind-mounting `/run/resolv.conf` fixed it.
- Second turn: wake, speech, reply spoken through the speaker. **A full voice turn on native Linux.**

## Still to do
- Image: start echod at boot under a restart loop (it exits to restart itself, e.g. on a time zone
  change), resolv.conf in `/run`, persistent state in a small file on userdata, a quieter boot test.
- echod reads a wrong CPU temperature sensor (reports 123 °C; `mtktscpu` says ~46 °C). *Corrected in docs/32: the 123 was °F (Home Assistant shows US units), about 50 °C, and it is `mtktscpu`; the reading was right.*
- The hardware echo reference (hw:0,3), buttons, the mute switch.
- The screen, backlight and touch: nothing drives them yet.
