# 10 — Recovery-ADB test: A/B slot fallback + a USB power hazard

**Date:** 2026-12-09, ~16:12–16:22 ET. Approved: flash `boot_b` with `boot_b-recovery-adb.img` and
test a recovery ADB shell. Outcome: **the test could not run yet** — two things got in the way, both
now understood. Only `boot_b` was written; the clock is healthy on stock slot A.

## 1. The flash worked, but the clock won't boot slot B
`boot_b-recovery-adb.img` was written to `boot_b` (full 65536 sectors, verified by mtkclient). But in
fastboot the slot state was:

| var | A | B |
|---|---|---|
| `slot-successful` | **yes** | **no** |
| `slot-unbootable` | no | **yes** |
| `current-slot` | **a (active)** | |

**The bootloader has marked slot B unbootable and fell back to stock slot A.** A/B devices expect the
OS to call `markBootSuccessful` after a good boot; our modified `boot_b` (failing AVB, and/or never
signalling success) was retried and then abandoned, switching the active slot to A.

### Correction to step 07
This changes the step-07 conclusion. There we saw the Magisk `boot_b` "boot fine to stock UI with no
ADB" and attributed it to *"Android 8.1 is pre-2SI so the boot ramdisk only runs in recovery."* More
likely we were watching **stock slot A boot after a fallback**, not our slot B at all. The pre-2SI
point may still be true, but it is **not** what that test demonstrated. Treat step 07's "why" as
**unconfirmed**; `docs/07` has been annotated to point here.

### To actually boot our slot B image (pending Eric's OK)
`fastboot set-active:b` makes B active again (clears unbootable, resets retry) — **reversible**
(`set-active:a`), writes no partition. Then `fastboot oem reboot-recovery` boots slot B's recovery =
our ADB image. Slot B may re-mark itself unbootable after later normal boots, but a one-shot recovery
boot is enough for the test. If it proves too flaky, the fuller fix is **disabling AVB verification**
(flash `vbmeta` with `--flags 2`) so modified images stop being rejected — a bigger write, asked
separately.

## 2. ⚠️ USB power hazard (important, hardware)
While setting up a full (recovery) boot, Eric connected the clock's **power adapter and the USB-A↔USB-A
cable to the PC at the same time**, and the PC's **keyboard and mouse dropped** (USB controller
overcurrent trip). They recovered when the clock's cable was unplugged; no damage.

**Cause:** the clock's USB-A port is a **host/charge port that outputs +5 V VBUS**. With the clock
powered by its adapter, its VBUS fights the PC's VBUS over the A-to-A cable → the PC port trips its
overcurrent protection and resets (taking other devices on that controller with it). USB-only sessions
(BROM/fastboot, no adapter) were fine because the clock was being powered *by* the PC, not back-feeding
it.

### Rule (now standard for this project)
**Never connect the clock's power adapter and the A-to-A USB cable at the same time.**
- **Flash / BROM / fastboot:** USB cable only, **no adapter** (proven all day).
- **Full boot (recovery/normal) that needs more power:** either (a) try it on **USB power alone**
  (recovery is lightweight — screen can stay off), or (b) use a **data-only cable / USB power-blocker**
  (VBUS pin disconnected) so the adapter powers the clock while the cable carries data only.
- **Recommended:** make or buy a **data-only A-to-A cable** (tape over the VBUS pin) or an inline USB
  data-only adapter, then the adapter+data combo is safe.

## Current state
- Clock: healthy, **stock slot A** active and booting normally. `boot_b` holds the recovery-adb test
  image (inert while slot B is inactive).
- Dev PC: keyboard/mouse/receiver back to normal.
- **Next:** with Eric's OK, retry the recovery-ADB test **USB-cable-only (no adapter)** after
  `set-active:b` — see §1. Get a data-only cable if USB power alone is not enough.

## Undo (unchanged)
`python mtk.py w boot_b ..\lenovo-smart-clock-backup\boot_b.bin --noreconnect` restores stock `boot_b`
(verified copies on C:, D:, USB E:). `set-active:a` restores the stock active slot.
