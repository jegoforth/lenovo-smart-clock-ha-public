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

### Attempted (Eric approved "flip to slot B"): set-active didn't un-reject B
Ran `fastboot --set-active=b`. It moved `current-slot` to **b**, but on this LK it did **not** clear
B's bootability metadata — immediately after, `slot-unbootable:b` was still **yes** and
`slot-retry-count:b` still **0**. So this LK's set-active only flips the pointer; it does not reset
unbootable/retries the way AOSP's does. A normal boot would still fall back to A. (Undo: `set-active:a`,
or just let it fall back — see below.)

Then `fastboot reboot recovery` — but that's where the hardware problem (§2) made the test
**unsafe to continue**, so the slot question is moot for now. To boot B later we'll likely need to
either reset B's bootctrl metadata in `misc` **or disable AVB verification** (`vbmeta --flags 2`) —
both are writes that need a **separate OK**, and neither is worth doing until the cabling (§2) is solved.

## 2. ⚠️ USB power hazard (important, hardware) — worse than first thought
**First incident:** Eric connected the clock's **power adapter and the USB-A↔USB-A cable to the PC at
the same time**, and the PC's **keyboard and mouse dropped** (USB controller overcurrent trip). They
recovered when the clock's cable was unplugged; no damage.

**Second incident — the key one:** on the `reboot recovery` attempt the clock was on **USB power only
(no adapter)**, and the keyboard/mouse **dropped again**. That rules out the adapter as the sole cause.

**Refined cause:** the clock's USB-A port is a **host port that drives +5 V VBUS whenever a kernel is
running**. In BROM/fastboot the SoC is a passive USB *device* (no VBUS out), so those sessions over the
A-to-A cable are fine. But the moment the clock **boots a kernel** (recovery *or* normal Android), it
energizes the port as a host and back-feeds 5 V into the PC through the A-to-A cable → the PC's port
trips overcurrent and resets. The adapter made it worse, but a full boot alone is enough.

**Consequence for this project:** we **cannot do an ADB-over-USB test with this A-to-A cable at all** —
any boot that could give us adb is exactly the condition that back-feeds the PC. A **data-only cable
(VBUS pin cut)** is required before any recovery/normal-boot ADB test. The **UART console** is the
cleaner alternative and avoids the USB-host conflict entirely.

### Rule (now standard for this project)
**The A-to-A cable is safe only while the clock stays in BROM/fastboot (passive device mode). Never let
the clock boot a kernel with that cable plugged into the PC, and never pair it with the power adapter.**
- **Flash / BROM / fastboot:** USB cable only, **no adapter** (proven all day). Safe.
- **Any ADB test (recovery/normal boot):** **do not** use the A-to-A cable — the clock back-feeds the PC
  as soon as it boots. Use a **data-only cable (VBUS pin cut)** or the **UART console** instead.
- **Recommended hardware:** a **data-only A-to-A cable** (tape/cut the VBUS pin) or an inline USB
  "data-only / power-blocker" adapter; and the USB-to-UART adapter Eric already has (check it is
  **1.8 V**-capable before connecting — MT8167 UART is 1.8 V, a 3.3 V adapter can damage the SoC).
- Keep the clock's cable and the Logitech receiver on **different PC USB controllers** so a trip can't
  take the receiver down with it.

## Current state
- Clock: healthy. Active slot is currently **b** (set by `--set-active=b`) but B is unbootable, so a
  normal power-on **self-recovers to stock slot A** and boots the normal Google clock. `boot_b` holds
  the recovery-adb test image (inert while B is rejected). To make the slot pointer tidy again,
  `fastboot --set-active=a` next time it's in fastboot (optional — it falls back on its own).
- Dev PC: keyboard/mouse/receiver recover once the clock cable is unplugged.
- **Blocked on hardware:** the ADB-over-USB test cannot proceed with the A-to-A cable (§2). 
- **Next steps (when ready):**
  1. Get a **data-only A-to-A cable** or set up the **UART console** (1.8 V check first).
  2. Then decide the slot/verification fix (reset B's bootctrl in `misc`, or `vbmeta --flags 2`) — needs
     a separate OK.
  3. Re-attempt the recovery (or UART) root-shell test and pull read-only diagnostics.

## Undo (unchanged)
`python mtk.py w boot_b ..\lenovo-smart-clock-backup\boot_b.bin --noreconnect` restores stock `boot_b`
(verified copies on C:, D:, USB E:). `set-active:a` restores the stock active slot.
