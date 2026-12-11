# 25. v17: speaker and microphones work under native Linux (2026-12-11)

v17 ([research/v17/init](../research/v17/init)) replays Lenovo's OEM-app setup from docs/24:

```
2.26  mixer init done
amp_hiz.bin:  11 writes, 0 failed      (/dev/i2c-2, 0x2c, TAS5805M)
amp_init.bin: 1666 writes, 0 failed
4.00  amp init: 0
mic_init.bin: 46 writes, 0 failed      (/dev/i2c-1, 0x1b, TLV320 ADC, after the GPIO 411 reset pulse)
9.02  tinyplay hw:0,4: 0
```

- Android Things' `I2C1`/`I2C2` are Linux `/dev/i2c-1`/`/dev/i2c-2`.
- **Speaker:** the three-note test (48 kHz S16 stereo on hw:0,4) was heard clearly at the clock.
- **Mics:** `tinycap` on hw:0,1 (TDM, 48 kHz, S32, 2 ch) recorded both channels. The floor is about
  -84 dBFS; speech and claps near the clock reached about -56 dBFS (1 s RMS). Both channels are live.
  (The static tinycap here takes `-t` for duration, not `-T`.)

## State of native Linux on the clock
| Works | How |
|---|---|
| Boot our `/init` from system_a | dm-verity root rebuilt, vbmeta digest patched (docs/16, docs/21) |
| Wi-Fi + DHCP + SSH | vendor `wlan_drv_gen4_mt7668.ko` + all vendor firmware, wpa_supplicant, udhcpc, dropbear (docs/23) |
| USB stick | bind a configfs gadget to `musb-hdrc` first (docs/22) |
| Speaker | mixer (`tinymix set`, no `-D`) + TAS5805M init over I2C (docs/24) |
| Microphones | GPIO 411 reset + TLV320 init over I2C, capture hw:0,1 |
| Not yet | display/backlight, touch, buttons, LEDs, the TECHO5 satellite stack itself |

Every test so far reverted to v9b (Android + TECHO5 Panel) afterwards; the slot A retry count reset to 7 each time.
