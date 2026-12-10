# Step 14 — ADB-over-Wi-Fi: v1/v2 flashes, outcome, and the v3 plan

Goal of this step: get a root shell on the clock **without** the serial cable or
disassembly, by making the stock `system_b` start `adbd` on a TCP port so it can
be reached with `adb connect <clock-ip>:5555` over the LAN. This is viable
because AVB verification is already disabled on slot B (`vbmeta_b` flags=2), so a
modified `system_b` boots.

All device writes in this step were done in single mtkclient BROM sessions
(Vol+ replug, A-to-A USB only, no power adapter — passive peripheral mode, no
VBUS back-feed), each with Eric's explicit approval.

## What was flashed

### v1 (first attempt)
Three partitions written to slot B:
- `boot_b` ← **stock** `boot_b.bin` (unchanged)
- `system_b` ← `system_b-netadb.bin`
- `misc` ← `misc-netadb-slotB.bin` (slot B active, priority 15, tries 7, not-successful)

`system_b-netadb.bin` = stock `system_b` + two edits:
- `/default.prop`: `ro.secure=1→0`, `ro.adb.secure=1→0`, `ro.debuggable=0→1`
- new `/system/etc/init/zz-netadb.rc`:
  ```
  on property:sys.boot_completed=1
      setprop service.adb.tcp.port 5555
      start adbd
  ```

**Outcome:** the clock booted slot B cleanly to its normal "Link account /
Office clock" home screen and rejoined the "Office" Wi-Fi at <clock-ip>
(MAC <wifi-mac>). This **proves the whole approach works** — verity-off
boot, the offline ext4 edits, the SELinux labels, and the A/B fallback are all
sound. **But** `adb connect` was refused and a scan of 5555/5037/5900/22/23/8080/4444
showed every port closed while ping succeeded. So `adbd` never opened a TCP
listener.

### v2 (second attempt)
Rewrote `system_b` ← `system_b-netadb-v2.bin` and `misc` (reset tries to 7);
`boot_b`/`vbmeta_b` left as-is. v2 added robustness:
- `/default.prop` additionally sets `service.adb.tcp.port=5555` and
  `persist.adb.tcp.port=5555` (port present from the very first moment of init,
  before any `adbd` could start).
- `zz-netadb.rc` added an **ungated** trigger (`on property:ro.debuggable=1`,
  which fires early from default.prop regardless of provisioning state) plus a
  `restart adbd` on `boot_completed`.

**Outcome:** identical — booted fine, rejoined Wi-Fi, but port 5555 still refused
~15+ minutes after boot (well past `boot_completed`). So the problem is **not**
simply the trigger timing or the port not being set.

## Diagnosis

Both v1 and v2 used a bare `start adbd`. On this MediaTek (mt8516/mt8167) build,
`adbd` is defined `disabled` and is normally brought up by the device's own USB
config path, not by a direct `start`:

- `init.rc` explicitly imports `/init.usb.rc` and `/init.${ro.hardware}.rc`
  (which auto-parse `/system/etc/init/*.rc`, so `zz-netadb.rc` *is* loaded).
- The real adb bring-up is gated on `sys.usb.config=adb` (+ `sys.usb.ffs.ready`
  / configfs), which sets up functionfs (`ffs.adb`) and only then `start adbd`.
  A bare `start adbd` without that sequence appears not to produce a working
  listener on this build.

Two remaining hypotheses, indistinguishable without on-device logs (which we
can't get without a shell — the thing we're trying to obtain):
1. **adbd isn't coming up via the native path** — most likely. Fix: trigger
   `sys.usb.config=adb` ourselves so the device's own init sequence does the
   proper functionfs + adbd setup, with `service.adb.tcp.port` already set so
   adbd also opens the TCP listener. Setting the gadget to peripheral/adb mode
   is safe on wall power (no VBUS back-feed; the UDC/configfs writes are
   non-blocking).
2. **SELinux (enforcing, user build) denies adbd the TCP bind** — less likely
   (`adb tcpip` is a standard feature that works under enforcing), but cheap to
   rule out with a permissive boot cmdline.

## v3 — built and verified offline (ready for one combined flash)

Prepared without touching the device. Both artifacts verified byte-for-byte.

- **`system_b-netadb-v3.bin`** — stock `system_b` + :
  - `/default.prop`: `ro.secure=0`, `ro.adb.secure=0`, `ro.debuggable=1`,
    `service.adb.tcp.port=5555`, `persist.adb.tcp.port=5555`
    (mode 0600, uid/gid 0, label `u:object_r:rootfs:s0`)
  - `/system/etc/init/zz-netadb.rc` (mode 0644, uid/gid 0, label
    `u:object_r:system_file:s0`):
    ```
    on property:ro.debuggable=1
        setprop service.adb.tcp.port 5555
        setprop sys.usb.config adb
        start adbd

    on property:sys.boot_completed=1
        setprop service.adb.tcp.port 5555
        setprop sys.usb.config adb
        restart adbd
    ```
  - `e2fsck -fy` clean. SHA256
    `b480709d29a7984ab5de3c54d25f36cbea51152e9cc08757f182437a00e22115`

- **`boot_b-permissive.img`** — stock `boot_b` with the kernel cmdline field
  (boot header offset 0x40) rewritten from
  `bootopt=64S3,32N2,64N2 buildvariant=user` to
  `… androidboot.selinux=permissive`. Direct header edit: exactly 31 bytes
  changed, kernel/ramdisk/dtb byte-identical. AVB hash no longer matches but
  verification is disabled, so it's not checked. SHA256
  `dcd7d0d5ffcf830d0e9532dd86913d96b44b4ece65c66d77d98068a3395b078d`
  (Caveat: some MTK LK builds ignore the boot-header cmdline; if so this is a
  no-op and adbd must come up via the native path in `system_b-v3`. It's
  insurance, not the primary fix.)

- **`misc-netadb-slotB.bin`** (unchanged from before) resets slot B to
  priority 15 / tries 7 / not-successful.

### Recommended next device write (needs Eric's approval)
One BROM session, slot B, all in one go:
- `boot_b` ← `boot_b-permissive.img`
- `system_b` ← `system_b-netadb-v3.bin`
- `misc` ← `misc-netadb-slotB.bin`

Then boot on wall power (off PC USB) and `adb connect <clock-ip>:5555`.

### Safety / recovery
Slot A is untouched (stock OIMJ.201212.001, Dec 2020) and remains the automatic
fallback: if slot B fails to boot 7 times it reverts to A. Stock backups of
`boot_b`, `system_b`, `vbmeta_b`, `misc` are in the backup folder (mirrored to
D: and USB) with hashes in `SHA256SUMS.txt`, so every change is reversible by
flashing the stock file back.

## If v3 also shows all ports closed
That would mean adbd cannot come up on TCP even via the native path under
permissive — pointing at a deeper USB-gadget/kernel issue. The next avenue would
be reading a persisted kernel log (pstore/ramoops/expdb) via BROM to see why
adbd exits, or moving directly to the custom-Linux-boot endgame rather than
coaxing stock Android.
