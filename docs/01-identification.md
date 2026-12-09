# 01: Identification (2026-12-09)

## What was done
1. Connected the clock to a Windows 11 PC by USB.
2. Held **Volume +** while plugging in power.
3. Windows showed an unknown "Android" device in Device Manager.

## Result: fastboot mode (MediaTek LK bootloader)

| Field | Value |
|---|---|
| USB VID:PID | `0BB4:0C01`, rev 0100 |
| Serial | `<serial>` |
| Compatible ID | `USB\Class_FF&SubClass_42&Prot_03`: the standard fastboot interface |
| Windows status | Error, problem code 28 (no driver installed) |

`0BB4:0C01` is the ID MediaTek LK bootloaders report in fastboot. This is **not** preloader or
BROM mode, which would show VID `0E8D`.

`adb devices -l` and `fastboot devices -l` both returned nothing, because Windows has no driver
bound to the device.

Tools: platform-tools adb 1.0.41 and fastboot 37.0.3.

Raw output: [`logs/01-identify.txt`](../logs/01-identify.txt)

## Next
- Bind a WinUSB driver (Google USB Driver / "Android Bootloader Interface").
- Run `fastboot getvar all` (read-only) and record the product, the lock state (`unlocked`,
  `secure`), the slots and the partition list.
