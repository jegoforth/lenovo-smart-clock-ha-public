# 27. v19: the clock as a standalone Linux voice satellite (2026-12-11)

v19 ([research/v19](../research/v19)) boots straight into TECHO5's daemon, with no help over SSH:

- `/init` sets up the amp and mic ADC (docs/24), plays one short quiet beep, joins Wi-Fi with
  Android's saved credentials, and starts `echod` under a restart loop once wlan0 has an address
  (echod exits to restart itself, for example on a time zone change).
- DHCP uses [sparrow.script](../research/v19/sparrow.script), which writes DNS to `/run/resolv.conf`
  (`/etc/resolv.conf` links there; the root is read-only).
- **Userdata is mounted read-write**, and only a new `techo5-linux` folder on it is written, bind-mounted
  as `/data`. Android's files are only read (Wi-Fi credentials, the Panel's wake word models, copied
  into `/data` the first time). Android ignores the folder, and v9b still boots as before.
- No timed reboot to fastboot.

Result: the clock came up, Home Assistant reconnected to it on its own (its pairing key was restored into
`/data` once over SSH), and "Hey Elspeth, what time is it?" was answered in full.

## The clock hears itself
The reply woke the clock (its own voice scored 0.94–0.98 as "Hey Elspeth"), which first cut the reply off
and, with a higher threshold, turned it down (echod lowers a reply on a near miss so an interruption is
heard). `echod tools echo` measured the speaker-to-mic lag at 92–122 samples (6–8 ms at 16 kHz), well within
the canceller's 1024 taps, but one delayed copy of the reference removes only 0.2–0.3 dB: Lenovo's amplifier
DSP reshapes the sound, and the canceller removes too little of it.

Workarounds for now:
- In Home Assistant, the clock's "Wake word threshold (playing)" is 0.99, and "Duck after a near miss" is off.
- In the port ([research/v18/echod-sparrow.patch](../research/v18/echod-sparrow.patch), second commit), only
  the stop word turns a reply down on the clock, not a wake word.

To do: better echo cancellation with this amplifier (or a hardware reference from hw:0,3), then bring the
threshold back down. The Wi-Fi country is not set (regulatory domain 00), so the clock uses 2.4 GHz only.

## v20 (same day)
[research/v20](../research/v20): v19 with the reply fix in the image's echod (the patch's second commit),
so it survives a reboot, and the Wi-Fi country set the way Android does (`COUNTRY US` to
`/proc/net/wlan/driver`, `country=US` in wpa_supplicant's config). The driver accepts the command but
the regulatory domain stays `00` and the clock stays on 2.4 GHz; parked, since the link is strong.

A power cycle on v19 and the v20 flash both came back to Home Assistant on their own, with settings kept.

The hardware echo reference (`DL1_AWB_Record`, hw:0,3) still fails to open: `ASoC: no BE found for DL
Capture`, with DL1 playing and with the internal codec's back end switched on, so the canceller keeps the
software reference.
