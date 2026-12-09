# 08 — Firmware analysis & Linux-port plan

**Date:** 2026-12-09. **All offline and read-only** — read from the backup `system_b` / `vendor_b` /
`oem_b` images with `debugfs` (no mounting, no root) and from the extracted boot DTB. Nothing was done
to the clock. Goal: map the hardware and plan a TECHO5-style Linux voice-satellite port.

## SoC & platform
- **MediaTek MT8167** (`ro.board.platform=mt8167`, board `mt8516`), **4× Cortex-A53** (ARM64-capable),
  PowerVR **GE8300** GPU. Stock runs a **32-bit** kernel `4.4.95+` (Android Things 8.1, SDK 27).
- This is the **same SoC family as the Xiaomi Mi Smart Clock (x04g, MT8167A)** — the device the
  current mainline MT8167 display work is being written and tested against (see Mainline below).

## Hardware map (from DTB + vendor HALs/firmware)
| Function | Part / node | Notes for Linux |
|---|---|---|
| Display | MIPI-DSI `disp_dsi0@14012000`, `panel@0`/`lcm` | small LCD, `ro.sf.lcd_density=320`. MT8167 DRM/DSI is landing upstream now. |
| Touch | **FocalTech FT6336U** on I²C `cap_touch@5d` | mainline `edt-ft5x06` driver covers FT6336; two panel variants (`FT6336U_KD`, `FT6336U_Holitech`). |
| Speaker amp | **TI TAS5782M** (I²C, `pins_tas5782m_reset_mute`) fed by I²S/TDM | mainline ASoC has `tas571x`/`tas5782m`. |
| Codec/AFE | MT8167 AFE `audio-controller@11140000` + **MT6392 PMIC codec** | mainline `mt8516`/`mt6397`-family ASoC. |
| Mics | **internal digital mics** via AFE DMIC (`AIN Mux=INT ADC`, `AIF TX Mux=Digital MIC`) | capture profile `VUL_DMIC`; AEC echo-ref via `AWB`. |
| Wi-Fi + BT | **MediaTek MT7668** (SDIO) | Wi-Fi `wlan_drv_gen4_mt7668.ko`, BT `btmtksdio.ko` + `/dev/stpbt`. **Needs firmware blobs (below).** |
| eMMC | `mmc@11120000`, `mtk-sd.ko` | mainline `mtk-sd` works. 7.3 GB Kioxia. |
| USB | MediaTek MUSB `usb20`/`musb_hdrc` (the USB-A port = SoC OTG) | gadget via configfs (`init.usb.configfs.rc`). |
| Sensors | ambient-light/proximity `als_ps@0` | for auto-brightness. |
| Buttons | `keypad@10002000` (volume/mute) + `mt6392keys` (power, on PMIC) | |
| Backlight/LED | `lights.mt8167` HAL, MT6392 regulators | |

Supporting config saved (text only): [`research/firmware-config/`](../research/firmware-config/)
(`audio_platform_info.xml`, `mixer_paths_0.xml`, vendor/system build.prop, `init.connectivity.rc`,
`vendor-manifest.xml`, `vendor-firmware-FILELIST.txt`) and [`research/modinfo/`](../research/modinfo/).

## Audio / mic pipeline (what the voice satellite needs)
- **Playback:** AFE → **TDM-OUT or I²S1/I²S3** → TAS5782M → speaker (`normal-playback tdmout speaker`,
  `… dl1-i2s3 speaker`).
- **Capture:** `PROFILE_CAPTURE_VUL_DMIC` — the AFE's internal digital-mic ADC. Routing
  `AIN Mux=INT ADC`, `AIF TX Mux=Digital MIC`. There is an **echo-reference** capture (`AWB`) used for
  acoustic echo cancellation. So on Linux we need: ASoC card with AFE + DMIC capture + TAS5782M
  playback, and (for good wake-word) an AEC step in software (echod/speexdsp), since the stock AEC is
  a MediaTek blob.
- Stock Assistant read the mic through the Android audio HAL (`audio.primary.mt8167.so`). On Linux
  this becomes a plain ALSA capture device; sample-rate/channels are set by the AFE, not fixed in a
  config we can read here (the HAL negotiates it).

## Firmware blobs required (proprietary — not in git)
From `vendor/firmware/` (list: `research/firmware-config/vendor-firmware-FILELIST.txt`). These are the
**only pieces that must come off this device** (or a matching stock image) for a Linux build:
- Wi-Fi/BT MT7668: `WIFI_RAM_CODE_MT7668.bin`, `WIFI_RAM_CODE2_SDIO_MT7668.bin`,
  `mt7668_patch_e2_hdr.bin`, `EEPROM_MT7668.bin`, `TxPwrLimit_MT76x8.dat`.
- Touch: `FT6336U_*.bin` (controller FW; often optional if the controller has its own flash).
- GPU: `rgx.fw.signed.22.40.54.30` (PowerVR — only needed for GPU accel, not for a framebuffer UI).
They are preserved in the backup (`vendor_b.bin`) and can be pulled anytime; **kept out of git.**

## Kernel / drivers
- Stock kernel `4.4.95+`, 32-bit, built **without** `CONFIG_IKCONFIG_PROC` (no embedded `.config` to
  extract). Driver set comes from `modules.dep` / `modules.builtin`:
  - **Loadable:** `wlan_drv_gen4_mt7668.ko` (Wi-Fi), `btmtksdio.ko` (BT) — MediaTek out-of-tree combo
    driver.
  - **Built-in:** `mtk-sd`/`mtk-sdio` (eMMC/SDIO), MUSB USB20, fbdev + MTK ION, DRM helpers,
    thermal `mt8167`.
- **Two realistic kernel routes** (see plan).

## Mainline Linux status for MT8167 (external)
- Core SoC bring-up (clocks, pinctrl, **mtk-sd eMMC**, UART, I²C) by Fabien Parent landed 2020–2021.
- **Display (DRM/DSI) is being upstreamed right now:** a v4 series (May 2026) adds the MT8167 display
  blocks and is **tested on the Xiaomi Mi Smart Clock x04g**. Still under review as of mid-2026, so a
  mainline framebuffer for our panel is close but may need carrying those patches.
- Wi-Fi/BT **MT7668 is not mainline**; it uses MediaTek's out-of-tree `gen4` driver (as on Android).
  This is the biggest kernel unknown.

Sources: [MT8167 display v4 series](https://lkml.iu.edu/2605.0/06598.html) ·
[linux-mediatek Feb 2026](https://lists.infradead.org/pipermail/linux-mediatek/2026-February/104158.html) ·
[MT8167 DT mmsys/DRM nodes (2021)](https://lore.kernel.org/lkml/20210405200821.2203458-4-fparent@baylibre.com/T/)

## TECHO5 — what we can reuse
TECHO5 (HuskerMinion) replaces Android/Fire OS on Amazon Echo devices with **Alpine Linux + one Go
daemon** that speaks the **ESPHome API** to Home Assistant, with on-device wake word and A/B OTA. The
Echo Show 5 (MediaTek, unlocked via the amonet BROM/LK exploit) is the closest sibling — same
"MediaTek smart display → Alpine → HA voice satellite" shape we want.

Reusable directly:
- **`echod` daemon** (Go): ESPHome-API voice-satellite protocol, wake word, media/TTS playback, screen
  — SoC-agnostic, needs only working ALSA in/out + a framebuffer/DRM display.
- **A/B OTA + boot approach** and the Alpine rootfs layout.
Not reusable as-is: the **kernel + DTB** (Echo Show 5 is a different MediaTek SoC) and the **amonet**
exploit (we already have our own unlock via mtkclient). We supply our own MT8167 kernel, DTB, and the
MT7668/display/audio drivers.

## Proposed porting plan
**Phase 0 — groundwork (done):** unlock, full backup, boot/DTB/firmware analysis (this doc).

**Phase 1 — get a Linux kernel booting from `boot_b` (reversible):**
- Option A (fastest): reuse the **stock 4.4.95 MediaTek kernel + its DTB** with a small initramfs that
  pivots to an Alpine rootfs. Keeps all stock drivers (MT7668, display, audio) working out of the box.
  Lowest driver risk; oldest kernel.
- Option B (cleanest): **mainline/`matthias.bgg` kernel** for MT8167, carrying the in-review display
  patches (proven on the x04g), plus the out-of-tree MT7668 driver. Best long-term; more work.
- Recommend **A first** to prove boot + audio + display + Wi-Fi, then migrate toward B.

**Phase 2 — rootfs & daemon:** Alpine armhf (match the 32-bit kernel) rootfs on `userdata`; bring up
ALSA (AFE DMIC capture + TAS5782M playback per `mixer_paths_0.xml`), MT7668 Wi-Fi with the firmware
blobs, then run TECHO5's `echod` against Home Assistant.

**Phase 3 — integration:** display/touch UI, software AEC for the mic, A/B OTA, keep stock boot as the
documented way back.

**Device-flash boundary:** everything so far is reversible via `w boot_b boot_b.bin`. Phase 1 still only
writes `boot_b` (test image), so the undo path is unchanged. No `userdata`/`system` writes until we
deliberately move the rootfs there — and that will get its own approval.
