# 30. Echo cancellation on the clock: on par with the Echo Shows (v24, 2026-12-12)

Status: **v24 flashed and running.** The clock uses TECHO5's WebRTC echo canceller (the `techo5-aec`
helper the Show images can carry). The wake word is heard over the clock's own speech, a reply stops
when interrupted, and the "Wake word threshold (playing)" guard of 0.99 set during v20 is back at 0.75.

## Measurements (live, announcements from Home Assistant through the clock's speaker)

| | Built-in filter (1024 taps), v23 | WebRTC (techo5-aec), v24 |
|---|---|---|
| Echo removed (echod's ERLE, best / at end) | 31 / 24 dB, 33 / 25 dB | 54 / 40 dB, 53 / 37 dB |
| Own "Hey Elspeth" in an announcement | near miss at 0.98 (would fire at any cutoff under it) | nothing logged, at cutoff 0.75 |
| "Hey Elspeth" said over an announcement | – | detected, peak 1.0, question answered |
| "Hey Elspeth, stop" over a reply | – | reply interrupted |

The software echo reference (lib/echoref, made from what the speaker sent; the AFE's hardware loopback does
not open on Lenovo's kernel, docs/29) is not the limit: over a 20 s announcement the echo sits a steady
136–138 samples (8.6 ms at 16 kHz) behind the reference, correlation 0.56–0.77, with no drift
([research/v24/echo-delay.py](../research/v24/echo-delay.py) on a `rawdump`). The microphones' floor is
-87 dBFS and the echo at normal volume about -46 dBFS, so the linear filter's 24–33 dB still left the
reply's own words 15+ dB over the floor — enough for microWakeWord. WebRTC's residual suppressor removes that.

An announcement (HA broadcast) keeps playing through a wake word; TECHO5 does that on every device. A reply
is interrupted.

## How
- `techo5-aec` is TECHO5's `tools/aec/techo5-aec.cpp`, compiled in an Alpine 3.25 armv7 root under QEMU
  against Alpine's `webrtc-audio-processing-1` (1.3) — the same way TECHO5's `tools/linux/build-aec.sh`
  does it ([research/v24/build-aec-helper.sh](../research/v24/build-aec-helper.sh)).
- The image adds the `webrtc-audio-processing-1` package (with libstdc++, libgcc) and the helper as
  `/usr/local/bin/techo5-aec`, next to echod, which finds it there and offers the engine.
- The engine choice is echod's saved setting (`microphone.cancel_engine: webrtc` in
  `/data/misc/techo5/state.json`, the "Echo canceller" select in Home Assistant); a fresh state starts on
  the built-in filter, as on every TECHO5 device.
- Cost: the helper idles at 0% and stays low while playing.

Image: `system_a-v24-linux.bin` 7f458ed0… / `vbmeta_a-v24.bin` 6ce3ecee… (research/v24/b24.sh; /init as v23).
