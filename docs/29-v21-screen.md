# 29. v21: TECHO5's screen build on the clock (2026-12-11)

Status: **flashed and running.** The clock shows TECHO5's clock face, reacts to touch (quick panel opens on a
swipe), and shows "Hey Elspeth" replies on screen; voice and volume as on v20.

## What changed from v20
- echod is now TECHO5's **Show build** (no build tags) with the clock as a runtime board, `sparrow`, detected
  from the device tree's only compatible, `mediatek,mt8167` — the way the ThinkSmart View is supported.
  Patch: [research/v21/echod-sparrow.patch](../research/v21/echod-sparrow.patch) (on TECHO5 d54c80b; the earlier
  Dot-build port is the first two commits).
  - **Screen:** a board output (`hardware/screen/sparrow.go`) through `/dev/mtk_disp_mgr`: three pages from the
    multimedia ION heap mapped for `M4U_PORT_DISP_OVL0`, shown with `DISP_IOCTL_SET_INPUT_BUFFER` (layer 0,
    `DISP_BUFFER_MVA`, RGBA8888) + `DISP_IOCTL_TRIGGER_SESSION`, after switching the primary session to direct link
    as `SESSION_USER_GUIEXT`. On exit the layer is taken down before the buffers are freed. Why not /dev/fb0: docs/28.
    The daemon is 32-bit, so the structs are the kernel's compat layouts (100-byte input config, 1284-byte session).
  - **Speaker:** hw:0,4, 48 kHz S24_LE in 32-bit, -10 dB trim, the Dot 3's curve, ring 6×1024 (kept over the AFE's
    36 KB SRAM limit), no vendor tuning, software echo reference.
  - **Mics:** hw:0,1, 2 ch S32_LE at 48 kHz → 16 kHz; hardware reference off (it never opens on this kernel).
  - **Touch:** `mtk-tpd`, 480×800 portrait axes onto the 800×480 canvas. The layouts (made for 960×480) fit.
  - **Updates:** keyed `arm-sparrow`, which no release carries.
- State moves to `/data/misc/techo5` (the Show build's). On first boot `/init` copies `/data/misc/echolocal` there if
  it has no `psk` yet, so the Home Assistant pairing carries over; the old folder is left as it was.
- `/etc/localtime` and `/etc/timezone` link to `/data/misc/techo5/` (feature/timezone keeps the zone HA gives there).

## Known gaps
- ~~Volume buttons and the mic switch~~: done in v22 (below).
- No light sensor; the CPU temperature sensor echod reads is the wrong zone. *Both corrected in docs/32: the light sensor is an LTR-578ALS on I2C0, now read by echod, and the CPU reading was right (it is shown in °F).*
- ~~5 GHz Wi-Fi~~: done in v25 (docs/31).
- ~~Echo cancellation is the software reference only~~: WebRTC canceller in v24 (docs/30).
- ~~Screen dark until Wi-Fi~~: fixed in v22/v23 (below).

Image: `system_a-v21-linux.bin` 23a7b1dc… / `vbmeta_a-v21.bin` a05bc3f1… (built by research/v21/b21.sh).

## v22 and v23: early screen, volume keys, microphone switch (2026-12-12)

Status: **v23 flashed and running.** The TECHO5 logo is up about a second after the boot chime (it was
dark for ~45 s), Home Assistant connects by itself once Wi-Fi joins (~30 s later), and Vol+, Vol- and
the microphone switch work. Files: [research/v23](../research/v23) (boot script, build script, the
TECHO5 patch: 4 commits on d54c80b, the last one being the controls).

- **Early screen.** `/init` starts echod right after the amp and microphone setup instead of after Wi-Fi
  joins; echod waits for the network itself and advertises when an address arrives. The Wi-Fi driver is
  loaded and wlan0 brought up *before* echod starts: echod takes its MAC (and so its name and Home
  Assistant identity) from `/sys/class/net/wlan0/address`, and v22, which started echod before the
  driver, came up with its API service off ("reading the factory MAC"). v23 fixes that.
- **Controls**, found by sampling the pin table while each was pressed (research/v23/btnwatch.sh):

  | Control | Where | Reads |
  |---|---|---|
  | Vol+ | keypad row 0 / col 0; the keypad node is `disabled` in Lenovo's device tree | pin 42 (KPCOL0) low while down |
  | Vol- | MT6392 home key; mtk-pmic-keys routes it to its GPIO (`mediatek,homekey-gpio` = 576) and never reports it as input | `/sys/class/gpio/gpio576/value` 1 while down |
  | Mic switch (back) | plain GPIO | pin 23: 1 mics on, 0 cut |

  Pins are read from `/sys/devices/platform/soc/1000b000.pinctrl/mt_gpio` (4th column = input level), which
  changes nothing; exporting pin 42 would switch it out of keypad mode. TECHO5 polls them at 25 Hz
  (`hardware/buttons/sparrow.go`, through a board hook beside the input readers), and
  `hardware/privacy/sparrow.go` reads the switch as a hardware mute, as on the ThinkSmart View: switching
  off mutes (wake words stop), switching on brings "Hey Elspeth" back after ~2 s.

Images: v22 `9ab3deab…`/`473109c6…`, v23 `system_a-v23-linux.bin` 0399e650… / `vbmeta_a-v23.bin` 57295b5c….
