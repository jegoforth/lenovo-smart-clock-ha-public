# 17: How Android drives the clock's audio (captured 2026-12-11)

Captured read-only from the running clock while Ava (Home Assistant voice satellite, ESPHome API) was
idle-listening and while HA played an announcement on it. Raw dumps are in
[research/android-audio-path/](../research/android-audio-path/): `mix_idle.txt` / `mix_play.txt`
(full `tinymix contents`), `pcm_state_idle.txt`, `play_state.txt` (playback hw_params sampled every
0.5 s), `audio_flinger.txt`, `audio_policy.txt`, `mixer_paths_0.xml`, `audio_platform_info.xml`,
`audio_policy_configuration.xml`, `asoc_debug.txt`, `i2c_devices.txt`.

## Hardware as the kernel sees it
- Sound card 0 `mt-snd-card`, machine driver compatible `mediatek,mt8516-mt7668-ref` (MediaTek's
  MT8516 reference board design, the same family as the Echo Dot 3rd gen / Echo Input).
- ASoC codecs: `mt8167-codec` (SoC internal ADDA) and the dummy codec. Front ends: DL1, DL2, VUL, AWB,
  TDM_IN, HDMI, DAI. Back ends: I2S, 2ND I2S, INT ADDA, TDM_IN_IO, MRG BT, PCM0.
- I2C: bus 0 has the FT6336 touch controller at 0x38, bus 2 has the SGM37603A backlight driver at 0x36.
  **No amplifier or ADC appears on I2C or in the device tree**, so the speaker amplifier and the mic
  front end are either hardware-strapped or set up by the boot firmware; Android does not program them.
- Audio HAL: `audio.primary.mt8167.so`, a generic table-driven HAL. All routing comes from
  `/vendor/etc/mixer_paths_0.xml` and `/vendor/etc/audio_platform_info.xml`; there is no vendor
  amplifier code in it. That means the whole audio setup can be reproduced on plain Linux with a few
  mixer settings.

## Speaker path (what the HAL does)
- Usecase PCM: **card 0 device 4** (`MultiMedia1_PLayback` = DL1), **48 kHz, S16_LE, 2 ch**,
  period 2016 frames, buffer 4032 frames.
- Mixer path `normal-playback dl1-i2s1 speaker`: **`O03 I05 Switch` = 1, `O04 I06 Switch` = 1**
  (DL1 left/right into interconnect outputs O03/O04), on top of the initial settings
  **`I2S O03_O04 Switch` = 1** and `INT ADDA O03_O04 Switch` = 0 (O03/O04 go out the external I2S, not
  the internal codec). Those two switches were the only mixer difference between idle and playback.
- That explains the silent raw tinyplay test earlier: the DL1 interconnect switches were off.
  On Linux, set the two switches before opening hw:0,4 and the speaker should play.

## Microphone path (what the HAL does)
- Usecase PCM: **card 0 device 1** (`TDM_Capture`), **48 kHz, S32_LE, 2 ch**, period 640, buffer 1280.
  Path `normal-capture tdmin speaker-mic` sets no controls; `AIN Mux` = EXT ADC from the initial settings.
- My earlier raw capture used 16 kHz / 8 ch and got two live but very quiet channels (about −80 dBFS).
  The HAL uses 48 kHz / 2 ch; the next raw test on Linux should copy that exactly and downsample to
  16 kHz in software for the wake word and HA.
- Echo reference: the platform table also defines `DL1_AWB_Record` (device 3) as the echo-reference
  capture, the same scheme TECHO5 uses on the Dot 3.
- HAL software gain for the speaker mic: 0. Wake word and STT through Ava worked at these levels.

Note: during earlier raw tests I changed `AIN Mux`, `AIF TX Mux`, `O09 I03` and `O10 I04` on the live
device (not persistent). They show in the idle dump and are not part of Android's capture path.

## What this means for the TECHO5 port
On Linux with the clock's own 4.4.95 kernel, audio needs no driver work, only:
1. `tinymix 'I2S O03_O04 Switch' 1`, `'INT ADDA O03_O04 Switch' 0`, `'O03 I05 Switch' 1`, `'O04 I06 Switch' 1`
2. play on hw:0,4 at 48 kHz S16_LE stereo (try 96 kHz/S24 later as TECHO5 found on the Dot 3's amp);
3. capture on hw:0,1 at 48 kHz S32_LE 2 ch; echo reference from hw:0,3.
