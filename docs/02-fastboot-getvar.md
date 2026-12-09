# 02: Driver binding and `fastboot getvar all` (2026-12-09)

## Driver
Google's USB driver (r13, `android_winusb.inf`) does not list `0BB4:0C01`, so Windows won't
choose it automatically. To bind it by hand in Device Manager:
right-click "Android" → **Update driver** → Browse my computer → Let me pick → Show All Devices →
**Have Disk** → `android_winusb.inf` → **Android Bootloader Interface** → accept the
compatibility warning.

After that, the device shows as *Android Bootloader Interface* (class AndroidUsbDeviceClass,
status OK) and `fastboot devices -l` lists `<serial> fastboot`. No registry change was needed.
To undo it: Device Manager → Uninstall device.

## Key values
Only read-only commands were run. Raw output: [`logs/02-getvar-all.txt`](../logs/02-getvar-all.txt)

| Variable | Value |
|---|---|
| product | `mt8167s` |
| variant | `mt8167s_som` (Android Things SoM build) |
| kernel | `lk` (MediaTek Little Kernel) |
| version-bootloader | `28a9690f0a13` |
| version-preloader | `00` |
| version | `0.5` |
| **unlocked** | **no** |
| **secure** | **yes** |
| warranty | yes |
| slot-count / current-slot | 2 / **b** (both slots successful, neither unbootable) |
| max-download-size | `0x6000000` (96 MiB) |
| logical / erase block | 0x200 / 0x80000 |
| at-attest-dh | `1:P256,2:curve25519`: Android Things attestation is present |

## Partition table
| Partition | Size | Type | A/B |
|---|---|---|---|
| preloader | 256 KiB | raw | |
| proinfo | 3 MiB | raw | |
| nvram | 5 MiB | raw | |
| misc | 1 MiB | raw | |
| kb / dkb | 2 MiB each | raw | |
| seccfg | 256 KiB | raw | |
| para | 512 KiB | raw | |
| frp | 1 MiB | raw | |
| metadata | 32 MiB | raw | |
| logo | 8 MiB | raw | |
| lk | 384 KiB | raw | yes |
| tee | 5 MiB | raw | yes |
| boot | 32 MiB | raw | yes |
| system | 512 MiB | ext4 | yes |
| vbmeta | 64 KiB | raw | yes |
| vendor | 64 MiB | ext4 | yes |
| oem_bootloader | 4 MiB | raw | yes |
| factory | 32 MiB | raw | |
| factory_bootloader | 16 MiB | raw | |
| oem | 500 MiB | raw | yes |
| userdata | ~5.0 GiB | ext4 | |

## What this tells us
- The bootloader is **locked and secure-boot is on**. Writing a custom boot or system image
  requires unlocking first.
- The layout is A/B with AVB (`vbmeta`), which is standard for Android Things.
- `seccfg` holds MediaTek's lock state. The `kb` / `dkb` partitions also exist on the Echo Dot's
  MediaTek layout.
- The likely unlock routes still need research: whether this LK accepts the official
  `fastboot flashing unlock` (Android Things dev boards do, consumer Smart Displays probably don't),
  or MediaTek BROM / preloader access with **mtkclient**, which supports MT8167. Nothing has been
  tried yet.

## Next
- Research: Lenovo Smart Clock / MT8167 Android Things unlock reports, mtkclient MT8167 support,
  and how to enter BROM on this board (key combination or test point).
- Before any write: take a full read-only backup of every partition (via mtkclient once BROM is
  reachable).
