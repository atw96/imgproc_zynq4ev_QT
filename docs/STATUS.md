# STATUS

- Branch: `feature/qt-ui`
- Public repo: https://github.com/atw96/imgproc_zynq4ev_QT
- Evidence files stay in local `reports/` and are not published.
- Current phase: P2 automated gates passed; P3–P7 board bring-up in progress
- Updated: 2026-12-27 12:45

## Gates

| Phase | Status | Evidence | Notes |
|---|---|---|---|
| P0 | partial | `reports/P0/` | Baseline recorded. HDMI visual 未验证. |
| P1 | partial | `reports/P1/timing_summary_irqfix.txt` | IRQ bitstream WNS=0.635 WHS=0.012. HDMI / JTAG OSD / J8 loopback 未验证. |
| P2 | pass (auto) | `reports/P2/p2_reboot5.txt` `reports/P2/p2_i2c_probe.txt` `reports/P2/sd_update_ttyul0.txt` | SD login, ssh, fb0, ttyUL0, i2c-0/1, UIO, i2cdetect 0x3C/0x39, 5 次软件重启通过. 相机需 GPIO 复位后才 ACK. |
| P3 | board partial | `reports/P3/board_runtime.txt` `reports/P3/board_cap_live.png` `reports/P4/deploy_sofhold.txt` | 板上 camera_ok=1，SOF-hold 部署后帧号恢复递增。HDMI 目视、J8 命令、1 h 目视 未验证. ADV7511 HPD=0. |
| P4 | board partial | `reports/P4/osd_regs_after_sofhold.txt` `reports/P4/board_fb0_menu_sofhold.png` `reports/P4/timing_sofhold.txt` | SOF-hold bitstream 已上板。blend enable=1，underrun 在实时帧下保持 0。板上 Qt 菜单已画出，中心透明。HDMI 透明区是否看到视频仍需目视. |
| P5 | sim pass | `reports/P5/pty_sim.txt` | 板上 pyserial 需接上 J8 菜单串口。 |
| P6 | board partial | `/tmp/imgproc_boxes.json` | 板上 blob fallback 约 14 ms，检出 1 框。NCNN NanoDet 未上板. |
| P7 | board partial | `reports/P7/aarch64/` `/opt/imgproc/releases/irq1` | 应用已部署并手动拉起。smoke 的 HDMI/J8 项未完. |

## Hardware / tools observed

- Board 10.0.0.10 ping/ssh OK. J7 console login OK. J8 menu UART not enumerated on the host.
- Live cmdline: `root=/dev/mmcblk0p2`
- BOOT.BIN sha256 `7414ce7a2458dc9d0be875f5037f073aed460ec97a1c94e41f344ecb80ec688c`
- image.ub sha256 `9a7cec3af58ea7078ed4a0e71d742f90fddf2310f2fd6c0403e9f89b1b88cdfb`
- SOF-hold bit sha256 `6c4d3f2eb864198dd3bb20389588a8876de1a5b4ab71aa374a1bc0566c30a5c3`
- Timing: WNS=1.154 WHS=0.010
- PL IRQ: i2c SPI 90/91, uartlite SPI 92. `/dev/ttyUL0` present.
- Linux `reboot` hangs after “Restarting system”; JTAG `rst -system` + `con` recovered this boot.
- After this boot, camera I2C bus busy once; SOFTR + GPIO reset + `reinit` restored streaming.

## Blockers

- `[人工]` HDMI 目视：菜单是否叠在实时视频上，透明区是否看到画面，是否有撕裂
- `[人工]` 确认 HDMI 显示器已接好。当前 ADV7511 HPD=0
- `[人工]` 插上 J8，使菜单串口出现后才能跑板上串口菜单
- `[人工]` P3 1 h / P7 8 h 目视与断电 20 次
- NCNN 模型尚未在板上推理

## Assumptions

- COCO 80 classes
- Capture only
- UART-only UI
- Default language Chinese
- This XSA disables SD0, so SD slot is `mmc0` / `mmcblk0`
