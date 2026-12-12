# 28. The screen under native Linux: first findings (2026-12-11)

Status: **picture shown (2026-12-11 23:35)** from an ION buffer; /dev/fb0 is unusable on this kernel. The voice satellite (v20) doesn't depend on any of this.

## What the kernel offers
- `/dev/fb0` from MediaTek's own `mtkfb` (not DRM: `/dev/dri/card0` is the PowerVR GPU, `pvrsrvkm`).
  480×800, 32 bpp, three pages (virtual 480×2400), line 1920 bytes, pixel order R0 G8 B16 A24, `smem_len` 4.6 MB.
- Panel: `st7701s_t400_wvga_dsi_vdo` (DSI video mode), refreshing at ~58 fps (RDMA0 transfer count).
- Backlight: `sgm37603a` on I2C bus 2, 0x36, exposed as `/sys/class/leds/lcd-backlight` (0–255). Writing it
  lights the panel (confirmed by eye). The image leaves it at 1 after boot.
- Touch: `mtk-tpd` on `/dev/input/event1`. Keys: `mtk-pmic-keys` on `event0`.

## Why nothing shows
Lenovo's GPL kernel source (`lenovo_smart_clock_opensource_0.114.10_201904`, `drivers/misc/mediatek/video/mt8167/videox`)
explains the path:
- `mtkfb_pan_display_impl` configures OVL layer 0 at the framebuffer page and calls `primary_display_trigger`.
- The primary display runs in **decouple** mode: OVL0 → WDMA0 into an internal buffer, RDMA0 → color/ccorr/aal/gamma/dither → DSI
  reads that buffer. `set_session_mode` to direct link (via `/dev/mtk_disp_mgr`, compat ioctl 209) is refused:
  "use decouple for disp mode capacility".
- After a pan the RDMA0 address moves between internal buffers (0xff200000 → 0xff600000), so frames are produced,
  yet the panel stays black. OVL0's layer 0 points at the framebuffer (0xff800000, RGBA8888, enabled).
- Neither inspection route works: `MTKFB_CAPTURE_FRAMEBUFFER` returns "do not support capture framebuffer with
  iommu" (32- and 64-bit callers), and there is no `/dev/mem`.

Next: trace the decouple path offline (WDMA output and the IOMMU mapping of the boot framebuffer and the
internal buffers), then a targeted live test. TECHO5 found the same wall on the Echo Show 5's 4.9 kernel
(docs/hardware.md "Display" in TECHO5) and used fbdev because that kernel kept direct link.

Tools: [research/screen](../research/screen): `fbfill.c` (paint bands, pan), `dispmode.c` (set the session mode), `fbcap.c` (capture attempt).

## Breakthrough (same evening)
Tested live with the owner watching the panel:
1. **DSI self-test pattern** (`echo -n dsipattern:ff0000 > /sys/kernel/debug/mtkfb`): solid red. Panel and DSI link work.
2. **Direct link mode**: `set_session_mode` is refused for the HWC user but accepted when `user = SESSION_USER_GUIEXT (1)`
   (`select_session_mode()` in `mtk_disp_mgr.c`). `dispmode 1 1` switches; MUTEX0 becomes ovl0→rdma0(direct)→color…→dsi0.
3. **OVL background** red with layer 0 disabled (register writes below): solid red. OVL and the PQ chain work.
4. **Root cause:** this kernel is built with `MTK_ONLY_KERNEL_DISP` (no `atag,videolfb` from lk). `mtkfb_probe` allocates the
   framebuffer with `allocat_decouple_buffer()` and gets back an IOMMU address (0xff800000), then calls
   `disp_hal_allocate_framebuffer()` which `ioremap`s that *IOMMU address as if it were physical*. `smem_start` and
   `screen_base` therefore point at nothing: `mmap` and `write()` on `/dev/fb0` are both lost, while OVL keeps reading the
   real (never written) buffer, which shows pale grey.
5. **Working route:** allocate from the multimedia ION heap (`heap_id_mask = 1<<10`), `ION_IOC_CUSTOM`/`ION_CMD_MULTIMEDIA`
   `ION_MM_CONFIG_BUFFER` with `module_id = M4U_PORT_DISP_OVL0 (0)`, then `ION_CMD_SYSTEM`/`ION_SYS_GET_PHYS` for the IOMMU
   address, `mmap` the shared fd and draw. Pointing OVL L0_ADDR (0x14007f40) at it showed the four test bands. ✔

Register access without the crashing debugfs command: `DISP_IOCTL_READ_REG`/`WRITE_REG` (`_IOW('x',1/2,{reg,val,mask})`)
on `/dev/mtk_disp_mgr`, by physical address within any display block. Do **not** use `regw:` in `/sys/kernel/debug/dispsys`:
its parser uses an uninitialised pointer and panics the kernel (it rebooted the clock once).

Next: submit frames properly with `DISP_IOCTL_SET_INPUT_BUFFER` (`src_phy_addr` = ION address, `buffer_source` MVA) plus
`DISP_IOCTL_TRIGGER_SESSION` instead of poking L0_ADDR, then a sparrow display backend in TECHO5.

Tools in [research/screen](../research/screen): `dispmode.c`, `dispreg.c`, `ionfb.c` (64-bit), `fbinfo.c`, `fbfill.c`.
