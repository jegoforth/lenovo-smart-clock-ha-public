# 19: TECHO5 Panel on the clock, Ava retired, v9b image (2026-12-11)

## TECHO5 Panel installed (Stage A of docs/18)
- APK: `techo5-panel-495965.apk` (v0.1.495965) from the official HuskerMinion/techo5-panel GitHub release,
  SHA256 `dd3ea5ff74c65740ab5ea463c862a0f40c4ad52473e19b1e0f25cd719911143d` (matches the release's version.json).
  minSdk 25, targetSdk 34; runs on the clock's Android 8.1 (API 27), 32-bit.
- Commands run over adb (shell uid), following the Panel install guide:
  ```
  adb install -r techo5-panel-495965.apk
  pm grant app.techo5.panel android.permission.RECORD_AUDIO
  appops set app.techo5.panel RECORD_AUDIO allow
  appops set app.techo5.panel REQUEST_INSTALL_PACKAGES allow
  appops set app.techo5.panel SYSTEM_ALERT_WINDOW allow
  cmd package set-home-activity app.techo5.panel/.MainActivity
  settings put secure enabled_accessibility_services app.techo5.panel/app.techo5.panel.HomeGuard
  settings put secure accessibility_enabled 1
  ```
  Before: `enabled_accessibility_services` = null, `accessibility_enabled` = 0; home was
  `com.google.assistant.core/.launcher.SystemLauncherShim`.
- Result: Panel is the home activity and in front ("TECHO5 Panel 0C979A", canvas 800x480, dpi 240).
  It listens on 6053 (ESPHome API), 8928 and 8181. HA added it via zeroconf discovery
  (ESPHome entry "TECHO5 Panel 0C979A", ~319 entities). Assist satellite state: idle. Default wake word
  "Alexa"; 11 wake words available. microWakeWord costs about 2.4 ms per 20 ms frame (about 13% of a core).
- Mic: Android records at 16 kHz for the daemon; the HAL keeps TDM capture (pcm1) running.

## Ava retired (kept installed as a fallback)
- Ava's "Autostart service" turned off, its service stopped (Stop) and the app force-stopped.
  The HA device "Android Voice Assistant" is now unavailable; it can be deleted in HA or revived by
  starting Ava again.

## Undo
- `adb uninstall app.techo5.panel`, then `adb shell settings put secure enabled_accessibility_services null`
  and `adb shell settings put secure accessibility_enabled 0`; Android falls back to its own launcher.
- To bring Ava back: open it, turn Autostart on, press Start.

## v9b system image (built, not flashed)
v9 launched Ava at boot. With Panel as the home app, Android starts it itself, so v9b drops that hook.
Otherwise the same as v9: no root shell on TCP 2323, log snapshots every 15 s for 10 minutes then every
5 minutes, Wi-Fi fallback, USB-stick hook, adb on 5555.
- `system_a-v9b-diag.bin` SHA256 `036c1a11a152e459e75d95974de85f3a4760226cfa29d28564a6ef5f066b483b`,
  system verity root `8099cb5b7b76297202603750cae3c30472c7677b` (tree rebuilt and checked, e2fsck clean)
- `vbmeta_a-v9b.bin` SHA256 `8c2ea176b074027f6c26131972705f492aee851b96b6dec3ffbfe7ebf3e7864d`
- Built from v8 with `research/v9/b9b.sh`, `hashtree.py`, `patchvb2.py` (v8 root `9d6d82f0…1ab1` -> v9b root).
- To flash (needs Vol+ fastboot at the clock): `fastboot flash system_a system_a-v9b-diag.bin`,
  `fastboot flash vbmeta_a vbmeta_a-v9b.bin`, `fastboot set_active a`, `fastboot reboot`.
  v9 (with the Ava hook) is superseded and should not be flashed.
