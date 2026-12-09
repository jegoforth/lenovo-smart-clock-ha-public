# 11 — USB port mode (the back-feed) + why slot B is unbootable

**PC-only analysis**, no device actions. Two questions from the back-feed incident (see
[10-recovery-adb.md](10-recovery-adb.md)): (1) is the rear USB-A port forced into **host** mode on
boot, and can we force **peripheral/gadget** mode via a DTB edit? (2) exactly **why** did slot B get
marked unbootable? Sources: the extracted boot_b DTS (`research/dts/boot_b-mt8167.dts`), and the
backed-up `vbmeta_b.bin`, `boot_*`, `misc.bin`, `para.bin`.

> Numbered 11, not "10-usb-mode-and-slotb", because `docs/10-recovery-adb.md` already exists.

---

## 1. The USB-A port and the 5 V back-feed

### The controller
`usb@11100000`, `compatible = "mediatek,mt8167-usb20"` — the legacy MediaTek **MUSB** OTG controller
(this is the rear USB-A port; `usb@11190000` usb11 is a separate internal 1.1 controller). Relevant
properties:

| property | value | meaning |
|---|---|---|
| `mode` | `<0x2>` | MUSB port mode = **PERIPHERAL** (1=host, 2=peripheral, 3=otg) — peripheral is the *configured default* |
| `mediatek,otg-enable` | present | enables **runtime role switching** via the ID pin |
| `iddig_gpio` | `<0x12 0x13 0x2>` | ID-detect pin = GPIO19, drives host/peripheral role |
| `drvvbus_gpio` | `<0x12 0x12 0x2>` | **VBUS-drive** pin = GPIO18, turns the port's 5 V output on/off |
| `usb-power-supply` | `&ldo_vusb` | PHY supply `vusb` 3.3 V (always-on); not the 5 V bus itself |

Pinctrl states on GPIO18 (the VBUS-drive line): `drvvbus_init` = output-low (VBUS off at probe),
`drvvbus_high` = output-high (**VBUS on**, host powers the bus), `drvvbus_low` = output-low (VBUS off).
`iddig_irq_init` sets GPIO19 as a pulled-up IRQ input.

### Why it back-feeds the PC
With `mediatek,otg-enable`, the MUSB driver watches the ID pin and **switches to host** when the role
logic says so; in host mode it asserts `drvvbus_high` → GPIO18 high → the board's 5 V switch drives
**VBUS out of the USB-A port**. On our A-to-A cable the PC is *also* driving 5 V, so the two sources
fight → the PC's USB controller trips overcurrent (took the keyboard/mouse down). This only happens
**once a kernel is running** — in BROM/fastboot the SoC is a passive USB device (no VBUS out), which is
why flashing over the same cable was always fine.

### The fix: force fixed peripheral in our DTB  → **answers the question: yes**
A DTB edit inside our own boot image can pin the port to gadget mode so it **never drives VBUS**:
1. **Remove `mediatek,otg-enable;`** — stops ID-based role switching; the port stays fixed at `mode`.
2. **Keep `mode = <0x2>`** (peripheral) — already the default.
3. Leave VBUS at `drvvbus_init`/`drvvbus_low` (output-low); without otg-enable the driver never applies
   `drvvbus_high`. (Belt-and-suspenders: drop `drvvbus_gpio`/`iddig_gpio` too.)

**Result if deployed:** the clock enumerates as a pure USB **gadget** → `adbd` over USB works **and**
there is **no 5 V back-feed**, so even the ordinary A-to-A cable becomes safe. This solves both the
ADB-over-USB blocker *and* the hardware hazard in software — **no special cable needed** — provided we
can get a modified boot image to actually run (see §2).

The DTB is an appended, gzipped blob on the 32-bit ARM kernel in the boot image; editing it means
unpack boot → extract/decompress DTB → `dtc` to DTS → edit → `dtc` back → re-append → repack. We
already have the DTS and `dtb2dts.py` tooling.

---

## 2. Why slot B is marked unbootable — it's AVB

### The evidence
`vbmeta_b.bin` (libavb 1.1, built by avbtool 1.2.0, `algorithm_type = 5` = SHA512_RSA4096, **signed**):
- **`flags = 0x00000000`** → AVB verification is **ON**.
- Contains a **`boot` hash descriptor**: `img_size=12836864`, sha256,
  `salt=968f0c99…727b`, `digest=7ea41181…6e79` (plus `oem_bootloader` and a `factory` descriptor).

Recomputing `sha256(salt + boot_image[:img_size])` for each candidate:

| image | AVB digest | verdict |
|---|---|---|
| **stock `boot_b.bin`** | `7ea41181…6e79` | **matches** → passes AVB |
| `boot_b-magisk.img` | `597f95fa…9986` | differs → **fails AVB** |
| `boot_b-recovery-adb.img` | `e182d939…d369` | differs → **fails AVB** |
| `boot_a.bin` | `883a3d0d…d8a2` | differs (it's slot A, checked by vbmeta_a) |

So every modified `boot_b` we flashed **fails vbmeta_b's boot hash**. With `flags=0`, the bootloader
treats slot B as failing verification; after its retry budget it marks the slot **unbootable** and
falls back to stock slot A — exactly what `getvar` showed (`slot-successful:b=no`,
`slot-unbootable:b=yes`). The earlier "patched boot booted fine" (step 07) was therefore **stock slot
A**, not our image.

### Where the A/B state lives
`misc.bin` holds an **`AvbABData`** struct at **offset 0x800** (magic `\0AB0`, v1.0). The backup (taken
before any edits) reads: slot A priority 14 / tries 0 / **successful 1**; slot B priority 15 / tries 0
/ **successful 1** — i.e. the healthy morning state (B active, both good). The live device now has B's
entry flipped to unsuccessful/unbootable in this same struct. `fastboot --set-active=b` rewrote the
*priority* (made B current) but did **not** reset `tries_remaining` or clear unbootable on this LK —
which is why the slot stayed rejected. `para.bin` confirms the bootloader is unlocked
(`ENV_v1…unlock_erase=pass`).

### The fix (needs a separate OK): disable AVB on slot B
Set `vbmeta_b` flags to **VERIFICATION_DISABLED** (`flags=2`, or `3` to also drop hashtree) and flash
it. On an **unlocked** device the broken vbmeta signature is tolerated, and `flags=2` makes libavb skip
the descriptor checks entirely → a modified `boot_b` boots, completes, and marks the slot successful →
**no more fallback**. (Equivalent to `fastboot --disable-verity --disable-verification flash vbmeta`.)
Patch point: the `flags` field is the big-endian u32 at vbmeta header **offset 120** (low byte at
0x7b). Alternatively, rewrite the `AvbABData` in `misc` (tries=7, clear unbootable, recompute crc32) —
but disabling AVB is cleaner and also lets *future* custom boots run.

---

## 3. Unified plan (all steps gated on Eric's explicit OK)
These two findings combine into one clean path to a root shell with **no special cable**:
1. **Disable AVB on slot B** — flash `vbmeta_b` with `flags=2`. Undo: reflash stock `vbmeta_b.bin`.
2. **Build a `boot_b` with the DTB edit** (fixed USB peripheral mode) + the adb/root changes.
3. **Flash it, `--set-active=b`, boot.** The clock comes up as a USB gadget → `adb` over the ordinary
   A-to-A cable, and it never back-feeds the PC.
4. Pull read-only diagnostics; then decide stock-root vs Linux bring-up.

Fallbacks if we'd rather not touch AVB yet: a **data-only cable** or the **UART console** (1.8 V) still
work and need no vbmeta change — but they don't fix the back-feed for everyday USB use the way the DTB
edit does.

**Nothing here has been done to the device.** Clock is healthy on stock slot A; all backups intact.
