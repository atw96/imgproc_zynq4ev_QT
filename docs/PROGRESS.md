# imgproc_mpsoc_QT 进展说明

- 日期：2026-12-27 12:41
- 分支：`feature/qt-ui`
- 公开仓库：https://github.com/atw96/imgproc_zynq4ev_QT
- 计划：`PLAN_QT_UI.md`
- 门禁状态：`docs/STATUS.md`
- 硬件：ALINX AXU4EVB / XCZU4EV + OV5640 + HDMI 1080p60
- 工具：Vivado / Vitis / PetaLinux 2020.1

本文只记录已有证据。未实测项一律写“未验证”。P0–P7 均未全部关门，因此还不能按计划进入下一阶段的“通过”结论。

## 1. 当前结论

板上 Linux 已起来，相机帧号在递增，Qt 菜单已画到 OSD 帧缓冲，SOF 对齐修复后的 bitstream 已部署。blend 欠载计数在实时视频下保持 0。

HDMI 上是否真正看到“实时视频 + 半透明菜单”，仍需人工目视。在此之前，P3、P4 保持 `board partial`。

## 2. 板上现状

| 项 | 实测 |
|---|---|
| 主机名 | `imgproc_qt` |
| 地址 | `10.0.0.10`，SSH 用户 `root`，密码见本机配置 |
| 启动介质 | SD，`root=/dev/mmcblk0p2`，Bootmode `SD_MODE1` |
| MAC | `00:0a:35:00:01:02` |
| 控制台 | J7，`ttyPS0` 115200 |
| 菜单串口 | J8，`ttyUL0` 115200 |
| 应用 | `/opt/imgproc/current -> /opt/imgproc/releases/irq1` |
| 进程 | `imgprocd`、`imgproc-ui`、`imgproc-detect` 在跑 |
| 采集 | `frm` 持续递增；2026-12-27 12:41 读到 `frm=5572` |
| OSD | blend `CTRL=1`，ID `0x4F534431`，underrun=`0` |
| HDMI | VDMA 在跑；ADV7511 `HPD=0` |
| 当前 BOOT.BIN | `7414ce7a2458dc9d0be875f5037f073aed460ec97a1c94e41f344ecb80ec688c` |
| 当前 image.ub | `9a7cec3af58ea7078ed4a0e71d742f90fddf2310f2fd6c0403e9f89b1b88cdfb` |

接线约定：

- PC `10.0.0.100` 直连板卡网口
- J7 看 Linux 控制台
- J8 做菜单串口，当前未接
- HDMI、相机、JTAG、SD 需保持连接

## 3. 阶段进展

| 阶段 | 状态 | 已完成 | 未关门 |
|---|---|---|---|
| P0 | partial | 基线时序/资源已记录：WNS=0.695，WHS=0.010 | 干净 clone 重建、HDMI 目视、裸机串口日志 |
| P1 | partial | OSD/UART BD、仿真、IRQ bitstream。当前 SOF-hold bit：WNS=1.154，WHS=0.010 | 裸机 HDMI 回归、JTAG 半透明测试图、J8 回环 |
| P2 | pass (auto) | SD 登录、SSH、fb0、ttyUL0、i2c-0/1、UIO、5 次软件重启 | 无自动项。相机仍需 GPIO 复位后才 ACK |
| P3 | board partial | `camera_ok=1`，帧号递增，socket CLI 可用，抓到实时帧 | HDMI 目视、J8 命令、1 h 目视 |
| P4 | board partial | PC 离屏页面图、板上菜单 framebuffer、SOF-hold 上板、underrun 停表 | HDMI 透明区目视、按键延迟、界面全开不掉帧、`kill -9` UI 恢复、人工审图 |
| P5 | sim pass | PTY 虚拟串口走通 CLI | 板上 J8/pyserial、10 min 随机字节 |
| P6 | board partial | blob fallback 约 14 ms，检出 1 框 | NCNN NanoDet 上板、IoU、实时帧率、停流 100 次、30 min 内存 |
| P7 | board partial | aarch64 应用已部署到 `/opt/imgproc/releases/irq1` | smoke 的 HDMI/J8 项、20 次断电、8 h 长稳、README 验收清单 |

计划要求按 P0→P7 顺序关门。当前是板级并行 bring-up，不是阶段通过。

## 4. 本次关键修复

现象：HDMI 能出 1080p 传感器画面，但没有菜单。板上 Qt 已经把菜单画进 `/dev/fb0`，blend 已打开，OSD VDMA 也在跑。欠载计数大约每秒加 60。

原因：`osd_blend` 要求视频 SOF 和 OSD SOF 同一拍对齐。OSD VDMA 自由跑，几乎对不上；未同步时又把 OSD SOF 丢掉，所以永远合不上。

修改：`files/sources_1/project/src/osd_blend.v` 在等待同步时扣住 OSD SOF，直到视频 SOF 到来。仿真 `sim/osd/tb_osd_blend.v` 通过。

重建注意：`osd_blend` 是 module-reference IP，必须重跑 OOC `zynq_imgproc_bd_osd_blend_0_0_synth_1`。只重置顶层 `synth_1` 会继续用旧 DCP。

部署结果：

- OOC DCP：91960 字节，2026-12-27 11:23:45
- bit：`6c4d3f2eb864198dd3bb20389588a8876de1a5b4ab71aa374a1bc0566c30a5c3`
- 时序：WNS=1.154357，WHS=0.009630
- 部署前 underrun：`0x7A614 -> 0x7A650` / 1 s
- 部署后 underrun：实时帧下保持 `0`

菜单 framebuffer：`reports/P4/board_fb0_menu_sofhold.png`。中心 alpha=0，导航栏和侧栏 alpha=217。这只证明软件画出了菜单，不能代替 HDMI 目视。

## 5. 已知问题

1. HDMI 目视未完成。ADV7511 `HPD=0`，需要确认显示器已接好，并看菜单是否叠在实时视频上、有无撕裂。
2. J8 未接，主机尚未枚举菜单串口。P5 板上串口菜单、P3/P7 的 J8 项无法跑。
3. 本次 Linux `reboot` 停在 `reboot: Restarting system`。恢复方法：JTAG `rst -system`，再对 A53#0 执行 `con`。不要只在 U-Boot 里 `boot`，那样不会重载 PL。
4. 本次启动后相机流停过一次：MIPI 计数冻结，`axi_iic_0` 状态 `0xC4`（bus busy），`i2c-0` 扫不到 `0x3C`。处理：向 `0xA0010040` 写 SOFTR `0xA`，GPIO 复位，再 `reinit`。之后帧号恢复递增。
5. `sensor_if` 测到的帧高是 1079，锁定条件要 1080，所以 `si_locked=0`。当前帧仍在写 DDR，HDMI 路径也在跑。
6. NCNN / NanoDet 未上板，识别仍是 blob fallback。
7. 源码已作为公开仓库初始版本整理。阶段门禁仍未全部通过，状态以 `docs/STATUS.md` 为准。

## 6. 红线执行情况

- 未写 `0xA0000008`
- 未烧写 QSPI / eMMC
- 裸机工程保留
- 当前 bitstream 时序满足 WNS≥0 且 WHS≥0

## 7. 证据索引

以下路径是本机 bring-up 记录。公开仓库不收录 `reports/`。

| 内容 | 路径 |
|---|---|
| 门禁表 | `docs/STATUS.md` |
| SOF-hold 时序 | `reports/P4/timing_sofhold.txt` `reports/P4/timing_summary_sofhold.txt` |
| 重建日志 | `reports/P4/rebuild_sofhold_ooc.log` |
| 打包记录 | `reports/P4/pack_sofhold.txt` |
| 部署记录 | `reports/P4/deploy_sofhold.txt` |
| 修复前欠载 | `reports/P4/osd_regs_before_sofhold_deploy.txt` |
| 修复后欠载 | `reports/P4/osd_regs_after_sofhold.txt` |
| 板上菜单图 | `reports/P4/board_fb0_menu_sofhold.png` |
| JTAG 恢复启动串口 | `reports/P4/com3_sofhold_jtagboot.txt` |
| 软件重启卡住 | `reports/P4/com3_sofhold_boot.txt` |
| 旧 BOOT.BIN 备份 | `reports/P4/BOOT.BIN.pre_sofhold` |
| 新 BOOT.BIN | `reports/P4/BOOT.BIN.sofhold` |
| P2 自动门禁 | `reports/P2/p2_reboot5.txt` `reports/P2/p2_i2c_probe.txt` |
| P3 板上运行 | `reports/P3/board_runtime.txt` `reports/P3/board_cap_live.png` |
| P5 仿真 | `reports/P5/pty_sim.txt` |

回退：把 `reports/P4/BOOT.BIN.pre_sofhold` 写回 SD 的 `BOOT.BIN`，然后整机复位，让 FSBL 重新加载 PL。旧镜像哈希是 `50a872e3063cba3e1878c9bf5afcc790d3904a318835418b593ca6ee722154c8`。

## 8. 交付前需要人工确认

1. HDMI 是否出实时画面，菜单是否叠加上去，透明区是否能看到视频。
2. 画面有无撕裂、菜单有无闪烁。
3. J8 是否接上，菜单串口是否出现。
4. HDMI 与 J8 的人工项确认后，再决定是否把对应阶段标为通过。

确认第 1、2 项之前，不能把 P3 或 P4 标为通过。

## 9. 建议后续顺序

1. 人工看 HDMI，记录结论。
2. 接上 J8，跑板上串口菜单。
3. 补 P4 剩余项：按键延迟、界面全开帧率、杀掉 UI 后自动恢复。
4. 上板 NCNN NanoDet。
5. 做 P7 smoke、8 h 长稳、20 次断电。
6. 阶段真正通过后，再更新门禁结论。
