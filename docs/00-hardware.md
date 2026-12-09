# 00: Hardware notes

Source: the FCC internal photos for FCC ID **O57CD24501F**
(<https://fccid.io/O57CD24501F/Internal-Photos/Internal-photos-4180940>; the main board is on
images 9, 10, 24 and 25 of the PDF). These notes come from the photos. Nothing has been checked
on the board itself yet.

## Main board
| Part | Marking / notes |
|---|---|
| SoC | MediaTek **MT8167A** (marking `MT8167A` / `1811-BZASH`) |
| Memory | Samsung MCP (eMMC + RAM), marking `KMFN60012M` |
| Wi-Fi / BT | MediaTek combo chip under a shield can next to the SoC |
| Connectors | Display FPC, a 6-pin white connector, a 3-pin white connector (probably the speaker) |
| Other | Two 220 µF capacitors. Many unlabelled round gold test pads. **No labelled USB or UART header.** |

## I/O daughterboard
- Silkscreen `LGAB400 REV-A3`.
- Carries the rear **USB-A** port (9-pin footprint, USB 3 style) and the mic-mute slide switch.
- Connects to the main board through a board-to-board FPC connector.
- **The USB-A port carries USB data.** Holding Vol+ at power-on brings up fastboot over this port
  (see [01-identification.md](01-identification.md)), so the case may not need to be opened.

## Related devices
MT8167 belongs to the same MediaTek family as these chips:
- MT8163: Echo Show 5
- MT8516: Echo Dot (3rd gen)

[TECHO5](https://github.com/HuskerMinion/techo5) supports both of those devices, and
[mtkclient](https://github.com/bkerler/mtkclient) supports this chip family. Both are useful
starting points.
