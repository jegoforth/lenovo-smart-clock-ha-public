# 31. 5 GHz Wi-Fi on the clock: TECHO5's band keeper, pinned by BSSID (v25, 2026-12-12)

Status: **v25 flashed and running.** The clock joins its network on 2.4 GHz at boot, as before. About
a minute after it gets an address, TECHO5's band keeper moves it to the network's strongest 5 GHz
radio, the same way the Echo Show images do.

## Results (live, on the bench network)

| | Band | Signal | Link rate |
|---|---|---|---|
| v24, as joined at boot | 2412 MHz | −36 dBm | 72 Mbit/s |
| Pinned by hand to channel 161 | 5805 MHz | −66 dBm | 351 Mbit/s |
| Pinned by hand to channel 64 (DFS) | 5320 MHz | −62 dBm | 390 Mbit/s, 3 ms to the router, no loss |
| v25 after boot (keeper) | 2412 MHz at 42 s, then 5805 MHz at 100 s | −65 dBm | 351 Mbit/s |

Home Assistant kept the satellite connected through each move.

## Why TECHO5's keeper alone did not move the clock
The keeper (`t5_wifi_prefer5` in TECHO5 `tools/linux/techo5-lib.sh`) pins the running supplicant to one
channel with `freq_list`, then reassociates. On the clock every move ended with "Authentication with
… timed out" after 10 s. The keeper then went back to every band, as designed.

The driver log showed the cause. wpa_supplicant sends `NL80211_CMD_CONNECT` with only `bssid_hint` and
`freq_hint` (5320 or 5805). The vendor MT7668 driver (`wlan_drv_gen4_mt7668.ko`, gen4) treats the
connect as by-name (`conn policy 0`). It searches its own scan list and joins the strongest radio with
that SSID, which here is the 2.4 GHz one at −36 dBm. The supplicant is still waiting on the radio it
asked for, so it times out.

When the network block carries a `bssid` (wpa_cli `set_network <id> bssid <addr>`), the supplicant sends
a hard `NL80211_ATTR_MAC`. The driver honours that, and the link moves to 5 GHz within 25 s.

Things that turned out not to matter:
- **Regulatory domain.** `iw reg get` stays at the world domain "00". `iw reg set US` changes nothing,
  because the driver registers `REGULATORY_CUSTOM_REG`. The driver's own "COUNTRY US" (through
  `/proc/net/wlan/driver`) is accepted. The 5 GHz channels are listed and scanned either way.
- **Wi-Fi NVRAM.** The driver reads `/data/nvram/APCFG/APRDEB/WIFI`, which this Linux layout does not
  have. Reloading the module with Android's copy bound read-only at that path gave the same result. Its
  MAC field is zero; the factory MAC comes from elsewhere, as before.

## What v25 changes
- [research/v25/wifi-keeper.sh](../research/v25/wifi-keeper.sh) installed as `/usr/local/lib/wifi-keeper.sh`.
  It is TECHO5's `t5_wifi_joined`, `t5_wifi_unpin` and `t5_wifi_prefer5` with one change:
  - Each move also pins the network to the strongest radio on the chosen channel, by BSSID.
  - Every place that clears the `freq_list` pin also clears the BSSID pin (`bssid any`).
  - TECHO5's thresholds and timings are kept as they are:
    - A 5 GHz radio counts as strong at −65 dBm or better.
    - The keeper moves to a stronger radio when it is 8 dB stronger.
    - A move that does not associate within 30 s falls back to every band for 30 minutes.
    - A pin comes off after the link is missing at two checks in a row (a router that changed channel).
- [research/v25/init](../research/v25/init) sources the keeper. Once wlan0 has an address, every fourth
  15-second pass (once a minute) it runs `t5_wifi_prefer5`, or `t5_wifi_unpin` when echod's "Prefer 5 GHz"
  is off (`/run/techo5/wifi-keep-band`), as TECHO5's `boot.sh` does. It runs in a subshell, because the
  keeper's plain shell variables would otherwise overwrite the loop's own.
- Nothing is saved: the pins live in the running supplicant, and each boot starts on every band.

Image: `system_a-v25-linux.bin` 8b9a6321… / `vbmeta_a-v25.bin` f9118087… (research/v25/b25.sh; /init as
v24 plus the keeper; echod and techo5-aec as v24).
