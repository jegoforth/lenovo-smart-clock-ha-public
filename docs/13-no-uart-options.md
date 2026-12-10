# 13 — Getting a shell WITHOUT a serial cable or opening the clock

**Date:** 2026-12-09 ~19:00 ET. **Scope:** PC-only, read-only research. Nothing was written to the
clock. Analysis is against the **backed-up images** (`lenovo-smart-clock-backup/`, mirrored on D: and the
USB stick) and public sources. **Every option below that writes to the clock needs Eric's explicit OK
first.**

**Question:** we can't get an ADB shell over USB (the running kernel won't put the USB-A port into device
mode — see docs/11–12). Is there a way to get a shell / visibility + control that needs **no UART adapter
and no disassembly**?

**Short answer:** yes — **ADB over Wi-Fi** (Route A). The clock is already on Wi-Fi ("Office clock"), the
stock OS already contains `adbd`, and `adbd` listens on **TCP without any USB** when one property is set.
Because AVB verification on `vbmeta_b` is already disabled, we can edit a copy of `system_b` offline and
flash it back **over BROM/USB (mtkclient) — the same no-disassembly, no-back-feed path we've been using.**
Then we reach the clock with `adb connect <clock-ip>:5555` over the LAN. USB device-mode is sidestepped
entirely.

---

## How the key facts were verified (all read-only, on `system_b.bin`)

`system_b.bin` is a **raw ext4** image (not sparse), so `debugfs` reads — and can even *edit* — it with
**no `sudo` and no mounting**. Findings:

| Check | Result |
|-------|--------|
| `/system/bin/adbd` exists | **Yes** (1,175,284 bytes, mode 0755) |
| adbd supports TCP | **Yes** — binary contains `service.adb.tcp.port`, `persist.adb.tcp.port`, and the log string *"adb service is not available. Falling back to TCP socket."* → it listens on TCP even with no USB |
| adbd service defined | `service adbd /system/bin/adbd --root_seclabel=u:r:su:s0` (in `/init.usb.rc`), `disabled` by default, started only by USB `sys.usb.config` triggers |
| adb locked down | `/default.prop`: `ro.secure=1`, `ro.adb.secure=1`, `ro.debuggable=0`, `persist.sys.usb.config=none`; `/system/build.prop`: `ro.build.type=user` → adb is OFF on a normal boot |
| init hooks we can use | `/init.rc` has `on property:sys.boot_completed=1` (line ~680) and `on property:ro.debuggable=1` (line ~724; it only does `start console`, **not** adbd) |
| offline edit is safe | `debugfs` build 1.47.2 supports `write`, `ea_get/ea_set` → we can add a file **and** give it the right **SELinux label**. Existing `/system/etc/init/*.rc` are `u:object_r:system_file:s0`; `/default.prop` is `u:object_r:rootfs:s0`. (Mislabeled files are the usual reason a hand-added `.rc` is silently ignored or won't boot — we can set the label, so this is handled.) |
| normal boot uses system init | root fs is **system-as-root**; `/init`, `/init.rc`, `/system/etc/init/` all live in `system_b`. The boot *ramdisk* is only used in **recovery** (`skip_initramfs` on a normal boot) — important for Route B below. |

---

## Route A — ADB over Wi-Fi  ✅ RECOMMENDED (lowest risk, no UART, no disassembly)

**Idea:** make the stock Android on slot B start `adbd` in TCP mode on every boot and accept connections
without on-screen approval. Reach it over the LAN.

**Exact offline edits** (to a **copy** of `system_b.bin`, via `debugfs -w`, contexts set with `ea_set`):
1. **`/default.prop`** → `ro.secure=0`, `ro.adb.secure=0`, `ro.debuggable=1` (keep its `rootfs` label).
   `ro.adb.secure=0` is what lets `adb connect` work with no screen to tap "Allow" and no pre-seeded key.
2. **Add `/system/etc/init/zz-netadb.rc`** (label `u:object_r:system_file:s0`):
   ```
   on property:sys.boot_completed=1
       setprop service.adb.tcp.port 5555
       start adbd
   ```
   `adbd` is already defined; starting it with `service.adb.tcp.port` set makes it a TCP listener. With
   `ro.debuggable=1`, `adb root` then gives a **root** shell.

**What must be true on the device for the modified `system_b` to boot (all already in place or one flash):**
- `vbmeta_b` verification **OFF** (already done — needed so the edited `system_b` isn't rejected by
  dm-verity/AVB). **Keep it off.**
- `misc` BCB **clear** (a *normal* boot, not recovery) and **slot B active** → restore stock `misc.bin`
  (clears BCB, leaves B active).
- `boot_b` stock (the recovery-ADB ramdisk is ignored on a normal boot anyway, but restore stock for
  cleanliness).

**Delivery (no UART, no opening the clock):** flash the modified `system_b` with **mtkclient in BROM
mode** (arm mtkclient, Vol+ replug). BROM is passive USB *device* mode — the port doesn't drive VBUS, so
no keyboard/mouse back-feed. A 512 MB write takes a few minutes.

**How we reach it:** find the clock's LAN IP (Eric's router DHCP table — hostname likely "Office clock" /
Lenovo; or Home Assistant device list), then on the PC:
```
adb connect <clock-ip>:5555
adb root && adb connect <clock-ip>:5555   # root shell
adb shell
```

**Risk:** Low. Worst case the edited `system_b` doesn't boot → slot A is still pristine, so
`fastboot --set-active=a` returns a normal clock. **Security note:** an open, unauthenticated adb port on
the LAN means anyone on that network could connect; fine briefly on a trusted home/office LAN, and we can
tighten later (re-enable key auth, firewall the port, or only start adbd on demand).

**Undo:** restore stock `system_b.bin` (+ `boot_b.bin`, `misc.bin`) over BROM → back to this morning's
known-good state. All stock images are backed up (×3).

---

## Route B — hook the normal-boot init via the boot ramdisk  ❌ NOT VIABLE HERE (collapses into A)

On this device a **normal boot is system-as-root** (`skip_initramfs`); the boot image's ramdisk is used
**only in recovery**. So there is no separate boot-ramdisk init to hook for a normal boot — the only init
that runs normally is the one **inside `system_b`**. Any "normal-boot init" change *is* a `system_b`
change, i.e. Route A. (This also explains why the earlier recovery-ADB image was a dead end for a normal
boot.) Nothing extra to gain here.

---

## Route C — MediaTek DA / mtkclient as a "console"  ⚠️ NOT A SHELL (but it's our delivery tool)

mtkclient's DA runs in the **preloader/BROM** context, not the running OS. It can read/write partitions
and raw memory, but it gives **no interactive OS shell** and no view of the live system. So it can't
*be* the shell. Its real value is as the **no-UART, no-disassembly delivery mechanism** for Route A (and
how we've flashed everything so far). Keep C as the tool, not the destination.

---

## Route D — telnet / dropbear SSH daemon in `system`  ◻️ FEASIBLE BUT STRICTLY MORE WORK THAN A

Same offline-edit mechanism as A, but instead of the already-present signed `adbd` we'd have to add a
foreign static **aarch64** binary (busybox `telnetd`, or `dropbear` + host keys) to `/system/bin`, write
an init service for it, set SELinux labels, **and** give it a workable SELinux domain (a daemon with no
policy is denied under enforcing SELinux, or forces us to go permissive — a bigger change). `adb` over TCP
(Route A) already gives a **root shell, file push/pull, and port-forwarding** using the OS's own signed
binary and existing `u:r:adbd` policy, so D's only real edge is native `scp`/SSH, which we don't need yet.
Revisit only if we later want a persistent SSH service.

---

## Ranked recommendation

1. **Route A — ADB over Wi-Fi.** Lowest risk, no UART, no disassembly, reuses stock signed `adbd`,
   fully reversible, and it's the natural control channel for the HA-satellite work that follows. **This
   is the one to do**, pending Eric's OK for the writes.
2. **Route D** (SSH/telnet in system) — only if a persistent non-adb daemon is wanted later.
3. **Route C** (mtkclient/DA) — not a shell; it's the delivery tool that makes A possible.
4. **Route B** — not viable on this device (no separate normal-boot ramdisk).

### What Route A needs from Eric (when he's ready — each is a device write, so explicit OK first)
- **A1 — his approval** to flash a modified `system_b` (+ restore stock `boot_b`/`misc`, keep `vbmeta_b`
  verify-off).
- **A2 — the clock's LAN IP**, or his OK to find it (router DHCP list / Home Assistant).
- Everything else (building and verifying the edited image offline) is PC-side and needs no device.

### Not done / open checks before executing A
- Build the edited `system_b` **copy** offline and re-verify every byte changed + SELinux labels (PC-only,
  can be prepped now without any device write).
- Confirm slot B's `system_b` boots to a working, Wi-Fi-joined OS (it shares `/data`, where Wi-Fi creds
  live, so it should rejoin "Office" — but it's untested since slot A has been the active slot).
- Decide the adb port and whether to keep `ro.adb.secure=0` or pre-seed an authorized key for better LAN
  safety.

**Sources (mechanism; Android Things-specific docs are gone since Google's 2021 end-of-support, but this
is stock AOSP behavior and the adbd binary on the device confirms it):**
- adb over network, `adb connect <ip>:5555` — https://developer.android.com/tools/adb
- `setprop service.adb.tcp.port 5555; stop adbd; start adbd` (and `-1` to revert) —
  https://docs.digi.com/resources/documentation/digidocs/embedded/android/oreo/cc6/android_t_faq-connect-adb

---

## STAGED (built + verified offline 2026-12-09 ~19:20 ET — nothing written to the clock)

Two images were built on the PC from the backups and fully verified. **No device was touched.** Awaiting
Eric's explicit go-ahead (decision card) before any flash.

### Artifacts (in `lenovo-smart-clock-backup/`, mirrored D: + USB)
| File | SHA-256 | Size |
|------|---------|------|
| `system_b-netadb.bin` | `437b74a7d939741f21deaec1fd34b5d5a7c08392f172f07e17e51978af48cc78` | 512 MiB |
| `misc-netadb-slotB.bin` | `78dc582a99a55236d479b070db1919448a6d375bc7400f1851a26c3d6e3d5ef1` | 1 MiB |

### Exactly what changed (and nothing else — `e2fsck -fy` clean, all other inodes untouched)
**`system_b-netadb.bin`** = copy of stock `system_b.bin` with two edits, made with `debugfs` (no mount/sudo),
SELinux labels set with `ea_set` and confirmed with `ea_list`:
1. **`/default.prop`** (mode 0600, `u:object_r:rootfs:s0` — both preserved): exactly three lines flipped,
   every other line byte-identical:
   - `ro.secure=1` → **`ro.secure=0`**
   - `ro.adb.secure=1` → **`ro.adb.secure=0`**  (lets `adb connect` work with no screen to tap "Allow")
   - `ro.debuggable=0` → **`ro.debuggable=1`**  (enables `adb root`)
2. **`/system/etc/init/zz-netadb.rc`** — NEW file, 86 bytes, mode 0644, `u:object_r:system_file:s0`
   (identical label to the sibling `installd.rc`):
   ```
   on property:sys.boot_completed=1
       setprop service.adb.tcp.port 5555
       start adbd
   ```

**`misc-netadb-slotB.bin`** = copy of stock `misc.bin`, **6 bytes changed** (CRC algorithm validated: the
recomputed CRC of the stock table matched the stored `0x119c9cae` before editing):
- `AvbABData` slot **B**: `(priority 15, tries 0, successful 1)` → **`(priority 15, tries 7, successful 0)`**
  (offsets `0x80d`,`0x80e`), CRC32 at `0x81c–0x81f` → `0x179272c2`.
- Slot **A** unchanged `(14, 0, 1)`; **BCB command @0x0 stays empty** (normal boot, NOT recovery).

### The single device session (one BROM write, no UART, no disassembly) — *pending Eric's OK*
Arm mtkclient, Vol+ replug, then from `lenovo-smart-clock-tools/mtkclient` (all four in one session; slot A
never addressed). `vbmeta_b-noverify.bin` is included to make the session self-contained even though the
device already has verification off:
```
MSYS_NO_PATHCONV=1 ../venv/Scripts/python.exe -u mtk.py w boot_b,system_b,vbmeta_b,misc \
  "<bk>/boot_b.bin,<bk>/system_b-netadb.bin,<bk>/vbmeta_b-noverify.bin,<bk>/misc-netadb-slotB.bin" \
  --noreconnect
```
- `boot_b` ← **stock** (normal boot is system-as-root; the recovery ramdisk is irrelevant).
- `system_b` ← **modified** (net-adb).  `vbmeta_b` ← **verify OFF** (required so modified system_b boots).
- `misc` ← slot B active, 7 tries, no recovery.  No separate `set_active` needed.
- system_b is 512 MiB → the write takes a few minutes. Then a no-button replug boots slot B normally.

**Reach it:** get the clock's LAN IP (router DHCP — "Office clock"/Lenovo; or Home Assistant), then:
`adb connect <ip>:5555` → `adb root` → `adb connect <ip>:5555` → `adb shell` (root).

### Fallback / safety
- **If modified system_b bootloops:** slot B's `tries` decrements each boot attempt → after 7 it is marked
  unbootable → bootloader falls back to **stock slot A** on its own. (Relies on the LK decrementing tries at
  boot — standard AVB-A/B. **Guaranteed backstop regardless:** slot A is pristine, so Vol+ → fastboot →
  `fastboot --set-active=a` restores a normal clock, exactly as we did after the earlier attempt.)
- **If it boots fine:** connect adb immediately. Because `update_verifier`/`bootctl` aren't present, the slot
  won't auto-mark "successful"; make B permanent over adb (or re-flash a misc with B `successful=1`). A
  powered clock rarely reboots 7× before we do this.

### Open risks to watch on first boot
1. **SELinux (enforcing, user build):** `adbd` binding TCP 5555 is normally permitted by the `adbd` policy
   (adb-over-wifi is a standard retail feature), but if a denial blocks it, the contingency is a boot_b with
   `androidboot.selinux=permissive` on its cmdline (would make boot_b non-stock — not done; try enforcing
   first).
2. **Wi-Fi persistence — CONFIRMED.** `/data` is a **single shared `userdata` partition** (fstab mounts
   `by-name/userdata`, no `_a`/`_b`, no slotselect), so Wi-Fi creds in `/data/misc/wifi/` are identical for
   both slots. Slot B's system is **newer** (Oct 2021 `OIMK.211005.001`) than slot A (Dec 2020
   `OIMJ.201212.001`), and the morning backup had **slot B active** — i.e. slot B is the OS the clock
   normally runs and the one that saved the "Office" creds. So booting modified slot B is same-version,
   reclaiming its own `/data`: it auto-rejoins Wi-Fi, no wipe/downgrade. (We can't read `/data` directly —
   it wasn't dumped — but the clock being on Wi-Fi proves the creds are present.) `/data` is `encryptable`
   via the shared `metadata` partition, which auto-unlocks headlessly and is slot-independent.
3. **Open, unauthenticated adb on the LAN** (`ro.adb.secure=0`): fine briefly on a trusted network; tighten
   afterward (key auth / firewall / stop adbd).

### Undo (full restore to the morning known-good state)
```
MSYS_NO_PATHCONV=1 ../venv/Scripts/python.exe -u mtk.py w boot_b,system_b,vbmeta_b,misc \
  "<bk>/boot_b.bin,<bk>/system_b.bin,<bk>/vbmeta_b.bin,<bk>/misc.bin" --noreconnect
```
All four stock images are in the backup (×3 drives). This restores verify-ON `vbmeta_b`, stock `system_b`,
stock `boot_b`, and the stock `misc` (slot B active, successful) — i.e. exactly this morning's state.
