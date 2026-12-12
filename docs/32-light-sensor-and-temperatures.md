# 32. Light sensor and temperatures under native Linux (v26, 2026-12-12)

Status: **tested live on v25 (echod swapped in RAM, no flash). v26 image built, not flashed yet.**
The clock now reports how bright the room is. Home Assistant shows it as `sensor.<clock>_lux`, and
TECHO5's screen auto-brightness and automatic light/dark theme use it, the same way they do on the
Echo Shows. The CPU temperature was never wrong. The radio temperature was: it read 0 °C, and it now
reads as unknown.

## The light sensor: LTR-578ALS on I2C0, read from user space
Earlier notes (docs/29) said the clock had no light sensor. It has one, but Lenovo's kernel has no
driver for it:

- The device tree's `als_ps@0` (docs/08) is MediaTek's empty hwmsensor placeholder from `mt8167.dtsi`.
  No driver binds to it, so there is no `/sys/class/misc/m_alsps_misc` and no input device. That is
  the path TECHO5 reads on the Echo Shows.
- Lenovo's Android Things OEM app (the same app that sets up the amplifier and the mic ADC, docs/24)
  drives the sensor from user space through Peripheral I/O. Its class `oemcustom.drivers.Ltr578` says:
  - Part: **Lite-On LTR-578ALS** (light and proximity), I2C address **0x53**, part id register 0x06 =
    0xb1. The app tries `I2C0` first, then `I2C1`. On the clock it answers on **`/dev/i2c-0`**, and
    nothing answers at 0x53 on i2c-1 or i2c-2.
  - Light on: gain register 0x05 = 0x04 (18x), measure-rate register 0x04 = 0x03 (20-bit, a reading
    every 500 ms), and set bit 1 of MAIN_CTRL (0x00).
  - Reading: MAIN_STATUS (0x07) bit 3 means new data. The count is 20 bits from registers 0x0D, 0x0E and
    the low nibble of 0x0F, low byte first.
  - Lux (production units, `Serials.isPVT`): **count / 3**, and a count of 3 or less is 0. Pre-production
    units use a piecewise formula instead. The datasheet gives count / 120 for this gain and resolution,
    so the ×40 in Lenovo's formula is for the light pipe and window in front of the sensor.
  - The app's own brightness adjustment (`getAdjustedLux`) is the user's brightness setting. TECHO5
    has its own (`Auto-brightness dimmest`), so this port does not copy it.
- Live check with a small probe tool ([research/v26/als578.go](../research/v26/als578.go), static
  armv7 Go binary, run from `/tmp`): `probe` found part 0xb1 on i2c-0, and `read 0 6` gave a count of
  143–144, or **48 lux**, in a lamp-lit room.

### In TECHO5
New file `echod/internal/hardware/ambient/ltr578.go`, built on the same pattern as the Skylight
Calendar's EM3071X, which is also read over `/dev/i2c-N` because it has no kernel driver. When
`layout.Sparrow()` is true, `ambient.Start` opens it: it checks the part id, applies Lenovo's
settings, and polls every 500 ms like the other polled sensors. On close, the light half is switched
off again. Unit tests cover the count assembly and the lux formula. Nothing else in TECHO5 had to
change: `diag` already reports `ambient.Get()` to Home Assistant as the lux sensor (sending as the light
changes), and the display already runs auto-brightness and the auto theme from it.

echod's log after the swap:
```
light sensor on device="/dev/i2c-0 0x53" period=500ms lux=49
service started service="light sensor" in=602ms
```
Home Assistant: `sensor.<clock>_lux` = 49 lx (before: unknown, because echod found no supported
sensor and kept restarting the service).

## Temperatures
Lenovo's kernel has three thermal zones:

| Zone | Reads | What it is |
|---|---|---|
| `mtktscpu` | 50.4 °C (load average about 4.5, 2 cores online at 1.5 GHz) | The SoC's own sensor, calibrated from efuse (`/proc/driver/thermal/tzcpu_read_temperature`: `g_adc_cali_en_t:1`) |
| `mtktspmic` | 45 °C | The MT6392 PMIC |
| `mtktswmt` | **0** | Wi-Fi |

- **CPU temperature was right all along.** echod already picks `mtktscpu`. Home Assistant shows US
  units, so 50.4 °C appears as **122.7 °F**. docs/26 and docs/29 read that 123 as °C; both now have a note.
- **The radio temperature was wrong (0 °C, shown as 32 °F).** `mtk_ts_wmt.c` gets the value from
  `mtk_wcn_cmb_stub_query_ctrl`, the WMT combo-chip stub. The clock's MT7668 is a separate SDIO chip,
  run by the gen4 driver, and that driver never registers with the stub, so the zone always reads 0.
  The gen4 driver has no temperature file either (`/proc/net/wlan/get_temperature` does not exist, and
  its wext "CurrentTemperature" is hard-coded to 0). TECHO5's `metrics.Temperatures` now skips an
  `mtktswmt` that reads exactly 0, as it already did for the Dot 5's `wifi_temp`. The existing
  fallbacks then find nothing, so Home Assistant shows **unknown** instead of 0.
- Note for later: every zone's `mode` is `disabled`. On Android, the thermal manager sets the zones
  up. Under this Linux nothing does, so the kernel's software trip points (CPU throttling at
  65/75/85/100 °C, reset at 117 °C) are not polled. The SoC's hardware thermal protection is separate
  from these zones. At 50 °C this has no effect, but it would matter for a hot enclosure.

## Files
- [research/v26/echod-sparrow.patch](../research/v26/echod-sparrow.patch): the whole TECHO5 sparrow
  series on d54c80b; the last commit is the light sensor and the radio reading.
- [research/v26/b26.sh](../research/v26/b26.sh), [research/v26/init](../research/v26/init): v25 with
  echod rebuilt (`echod-sparrow-v26`); `/init` differs only in its `v26` log prefix.
- [research/v26/als578.go](../research/v26/als578.go): the probe tool (`probe`, `read BUS [N]`).

Image: `system_a-v26-linux.bin` 44c90465… / `vbmeta_a-v26.bin` 67a88a07… The pipeline is unchanged:
`b26.sh`, then `hashtree.py` (root e9e589fc…), then `patchvb.py` on the stock `vbmeta_a.bin`. The
same steps rebuilt the v25 images byte for byte.
