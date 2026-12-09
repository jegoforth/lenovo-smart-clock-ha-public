# 12 — Disabling AVB + device-mode boot attempt (and what broke)

**Date:** 2026-12-09 ~18:00–18:30 ET. Approved writes (Eric, decision cards): (1) `vbmeta_b` with AVB
verification disabled, (2) `boot_b` with a USB-device-mode DTB edit + unauthenticated ADB in the
ramdisk, (3) `misc` to re-enable slot B and request a one-time recovery boot. Outcome: **AVB-disable
worked, but the USB device-mode DTB edit killed the USB port.** Clock recovered to stock slot A, unharmed.

## What we built (PC-side, all verified before flashing)
- **`vbmeta_b-noverify.bin`** — stock `vbmeta_b` with the header `flags` field (big-endian u32 at offset
  120) set to **2 = VERIFICATION_DISABLED**. Exactly 1 byte changed (0x7b: 00→02). On an unlocked device
  this makes libavb skip the boot hash check, so a modified `boot_b` is accepted.
- **`boot_b-devmode-adb.img`** (SHA `699ddfbd…1061`) — stock `boot_b`, two edits:
  - *Ramdisk:* `prop.default` → `ro.secure=0, ro.adb.secure=0, ro.debuggable=1` (unauth ADB in recovery).
  - *DTB (`kernel_dtb`):* removed **`mediatek,otg-enable`** from `/soc/usb@11100000`, intending to pin the
    port to `mode=2` (peripheral) so it never drives VBUS. Edited with the pure-python `fdt` lib,
    re-verified (property gone, `mode=2`, phandle 145 and tree intact), repacked with `magiskboot`.
- **`misc-bootB-recovery.bin`** — the backed-up stock `misc` with the BCB **command** field (offset 0)
  set to `boot-recovery`. Only 13 bytes differ from stock; the `AvbABData` slot table at 0x800 is
  **identical** to the backup (slot A prio14/tries0/succ1, slot B prio15/tries0/succ1 — both bootable,
  B active). AvbABData CRC therefore stays valid.

## What we flashed (mtkclient, BROM, USB-only, `--noreconnect`)
1. `vbmeta_b` ← `vbmeta_b-noverify.bin` (128 sectors) + `boot_b` ← `boot_b-devmode-adb.img` (65536
   sectors) — one BROM session, both 100% OK.
2. In fastboot, `--set-active=b` moved `current-slot` to b but **did not** clear `slot-unbootable:b`
   (this LK's set-active only moves the pointer — confirmed again).
3. `misc` ← `misc-bootB-recovery.bin` (2048 sectors, OK) to re-enable B + force recovery.
4. No-button USB-only boot.

## Result: boots, but USB is dead
- Screen: **backlight on, otherwise black** → the kernel booted and powered the panel.
- PC: **no ADB, no fastboot, no USB device of any kind** (full Device-Manager scan: only the Logitech
  receiver, root hub, xHCI controller — nothing from the clock).
- **Keyboard/mouse stayed working; no back-feed.**

### Diagnosis
The AVB-disable **worked** (the modified `boot_b` booted far enough to light the display — proof the
`flags=2` vbmeta is effective). The failure is the **DTB edit**: on this MediaTek **musb**
(`mediatek,mt8167-usb20`) controller, `mediatek,otg-enable` is not merely the OTG role switch — removing
it appears to **disable the USB block / gadget bring-up entirely**, so the port enumerates nothing. That
matches every symptom: boots (backlight), no USB (dead port), no back-feed (port never drives VBUS). So
"remove otg-enable to force peripheral" is **wrong** for this driver.

## Recovery (unharmed)
Forced off (hold power ~10 s) + Vol+ → fastboot. `getvar`: **`current-slot: a`**, slot A
successful/bootable; slot B reverted to **unbootable** (the failed boot was re-counted). The clock boots
stock slot A normally. Slot B still holds the (dormant) modified image + verification-off `vbmeta_b`.

## Lesson + next step
- Keep **AVB disabled** on slot B (`vbmeta_b-noverify` stays — it works).
- **Do not** force USB mode by deleting `otg-enable`. The USB gadget must stay functional. The correct
  no-back-feed tweak will be designed **empirically from a running shell** (inspect `/sys/class/udc`,
  `dmesg | grep -i musb`, the live role/VBUS behaviour) rather than guessing in the DTB.
- **Retry with the stock-USB recovery+ADB image** `boot_b-recovery-adb.img` (SHA `e0eda031…0184`): stock
  `boot_b` + ramdisk ADB only, **DTB untouched** (otg-enable intact → USB works). In **recovery** mode
  adbd brings up the gadget (device mode → no VBUS drive → no back-feed), so it should enumerate and give
  a root shell. One BROM session: `boot_b` ← recovery-adb image, `misc` ← re-enable B + boot-recovery
  (B reverted). `vbmeta_b` verification-off stays.

## Retry with stock-USB recovery image — USB works, but no device gadget
Approved (card "Yes, retry now"). One BROM session wrote `boot_b` ← **`boot_b-recovery-adb.img`**
(SHA `e0eda031…0184`, stock DTB + ADB ramdisk) and `misc` ← `misc-bootB-recovery.bin`. `vbmeta_b` stayed
verification-off. No-button boot.

**Result:** screen dark/backlit again. During early boot the PC briefly saw **"MT65xx"** — that is the
**MediaTek preloader's** own USB device (normal on every boot), *not* our recovery ADB. After the kernel
took over: **no USB device from the clock at all** — no ADB (VID 18D1:D001 per the recovery init), and
**no unknown/failed device either**. Keyboard/mouse stayed up (no back-feed). Not looping (preloader seen
once).

### Ramdisk analysis (read-only, `boot_b-recovery-adb.img`)
The recovery `init.rc` *does* wire up ADB — legacy `android_usb` gadget:
- `on fs`: `functions adb`, `idVendor 18D1 / idProduct D001`, functionfs at `/dev/usb-ffs/adb`, `enable 0`.
- `service adbd /sbin/adbd … --device_banner=recovery` (disabled by default).
- `on property:ro.debuggable=1`: `write …/android0/enable 1; start adbd`. **We set `ro.debuggable=1`**, so
  this fires. (`prop.default` also has `persist.sys.usb.config=none`, but this legacy path hardcodes
  `functions adb` and doesn't gate on `sys.usb.config`, so that's not the blocker.)

So the ADB software path exists and is triggered. Yet **nothing enumerates** — not even a broken
descriptor (which an `enable`-before-`adbd` ordering bug would produce). No device on the bus means the
kernel's **USB controller never attaches to the bus as a peripheral**.

### Leading hypothesis — UNCONFIRMED
The best current explanation (NOT yet verified — we have no live `dmesg`): under the running kernel this
**USB-A port may come up host-oriented** rather than as a USB *device*, so the `android_usb` gadget's
`enable 1` would have no device-mode UDC session to bind → no enumeration → no ADB. The preloader
enumerates because BROM/preloader use their **own** USB-device stack, independent of the kernel `musb`
driver. Forcing peripheral by deleting `mediatek,otg-enable` (step above) disabled USB entirely; the
*correct* knob (musb role / VBUS-session handling) can't be found blind over slow BROM cycles.

**Alternatives not ruled out:** recovery init may stall before the `ro.debuggable=1` trigger (fstab mount
failure); an `enable`-before-`adbd` ordering issue (though that would usually leave a *failed* descriptor
device on the bus, and we saw none); or recovery resetting/rebooting shortly after start. Distinguishing
these needs a **UART console** to read the live boot log — that is the next step, and it also sidesteps
USB entirely for the eventual Linux work. Requires a **1.8 V-capable USB-to-TTL** adapter (the USB-to-RS485
Eric has is unsuitable).

### Conclusion / next step: UART console
The deterministic path is a **UART serial console** — a text console over 3 wires that works regardless
of USB role, shows live `dmesg` (so we can see the `musb` role transitions and fix device-mode
properly), and is the right tool for the Linux bring-up anyway. **Requires a 1.8 V-capable USB-to-TTL
adapter** — Eric's USB-to-**RS485** adapter is unsuitable (differential bus, wrong levels, risky on 1.8 V
pins). Common FT232/CP2102 are 3.3/5 V only; need one with 1.8 V VCCIO (e.g. FT232H-based).

All built images are kept for re-use: `boot_b-recovery-adb.img`, `boot_b-devmode-adb.img`,
`vbmeta_b-noverify.bin`, `misc-bootB-recovery.bin`.

## Exact on-device state right now (Eric chose "Leave it as is", 6:49 PM ET — nothing restored)

| Partition | Slot A | Slot B |
|-----------|--------|--------|
| boot      | **stock** (untouched all session) | **`boot_b-recovery-adb.img`** (stock DTB + ADB ramdisk) |
| vbmeta    | **stock** (verify ON) | **verify OFF** (`flags=2`) |
| system    | stock (the running OS this morning) | factory/OTA state — we never touched it |
| dtbo/vendor etc. | untouched | untouched |

`misc` (as last written = `misc-bootB-recovery.bin`):
- **AvbABData @0x800:** A = prio 14 / tries 0 / succ 1 (bootable, *not* active); **B = prio 15 / tries 0 /
  succ 1 (bootable, ACTIVE).** → **the boot target is slot B**, not A.
- **BCB command @0x0:** we wrote `boot-recovery`. Its *live* value is **unknown** — stock recovery normally
  clears the BCB after reading it, and we can't tell whether recovery got far enough to do so without
  re-reading `misc` over BROM (a Vol+ replug).

> ⚠️ **Correction to the decision-card wording.** The "Leave it as is" card said the clock "stays on stock
> slot A for normal boots." That is **not** what the current `misc` says — the retry write set **slot B
> active (prio 15 > A's 14)**, and slot B is the modified slot. The clock is pointed at slot B.

### What the next power cycle will do (best inference, unconfirmed)
LK picks the highest-priority bootable slot = **B**. vbmeta_b verify is OFF, so the modified `boot_b`
loads. Then:
- **If the live BCB still says `boot-recovery`** → recovery boot of B → the dark/backlit, no-ADB state we
  observed (may sit or loop).
- **If recovery already cleared the BCB** → *normal* boot of `boot_b`; on this pre-2SI device
  `skip_initramfs` ignores the recovery ramdisk and mounts **system_b** as root. system_b is untouched
  factory/OTA — it may reach the clock UI or may hang. Untested.

Either way it will **not** boot stock slot A on its own and will **not** auto-fall-back to A (slot B is
valid: succ=1, verify off). A clean stock clock needs a deliberate restore (below).

## Undo / restore to the known-good morning state
All three stock images are in the backup (also on D: and the USB stick). Slot A was never touched.

1. **BROM session** (arm mtkclient, then Vol+ replug), from `lenovo-smart-clock-tools/mtkclient`:
   ```
   MSYS_NO_PATHCONV=1 ../venv/Scripts/python.exe -u mtk.py w boot_b,vbmeta_b,misc \
     "<backup>/boot_b.bin,<backup>/vbmeta_b.bin,<backup>/misc.bin" --noreconnect
   ```
   The backup `misc.bin` is the **morning** slot table (all stock, **B active**, BCB empty). Writing all
   three returns the device **exactly** to this morning's known-good state — the clock booted fine that way
   — so **no `--set-active` is needed**.
2. *(Optional, only if slot A is preferred as the boot target)* LK fastboot (Vol+ replug to fastboot):
   `fastboot --set-active=a`. Both slots are stock after step 1, so either slot boots a normal clock.

To **resume** the experiment later instead of restoring, leave everything as-is (or re-flash the kept
images `boot_b-recovery-adb.img` / `vbmeta_b-noverify.bin` / `misc-bootB-recovery.bin`) and proceed via the
UART console.
