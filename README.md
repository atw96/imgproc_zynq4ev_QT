# AXU4EVB OV5640 HDMI + Qt 图像处理

在 ALINX AXU4EVB（XCZU4EV）上采集 OV5640 的 MIPI 图像，经 PL 侧 ISP 写入 DDR，再由 AXI VDMA 和 OSD 混合输出 1080p60 HDMI。PS 侧跑 PetaLinux 2020.1：Qt 离屏界面、串口菜单和物品识别。裸机工程保留，作为回退路径。

仓库：https://github.com/atw96/imgproc_zynq4ev_QT

工具版本必须一致：Vivado 2020.1、Vitis 2020.1、PetaLinux 2020.1。器件 `xczu4ev-sfvc784-2-i`。

## 数据路径

```
OV5640 MIPI CSI-2
  -> mipi_csi2_rx_subsystem
  -> img_preprocessor / line buffer / detail / bilateral / CLAHE
  -> DDR 帧缓冲 0x60000000 / 0x607E9000 / 0x60FD2000
  -> axi_vdma_hdmi (MM2S) ─┐
                           ├─ osd_blend -> ADV7511 HDMI
OSD 帧缓冲 0x71000000 ─────┘
```

PL 用 `axi_iic_0` 配置相机，用另一路 AXI IIC 配置 ADV7511。菜单串口是 J8 上的 PL UARTLite，Linux 节点 `/dev/ttyUL0`，115200 8N1。

## 目录

| 路径 | 内容 |
| --- | --- |
| `files/` | RTL、约束、创建工程和 Block Design 的 Tcl |
| `vivado_proj/scripts/` | 综合、实现、OSD SOF 重建脚本。Vivado 工程本身不入库 |
| `vitis_project/imgproc_baremetal/src/` | 裸机固件，回退路径 |
| `linux/` | PetaLinux 配置、设备树、启动脚本和交叉编译 |
| `sw/` | `imgprocd`、Qt UI、检测进程 |
| `scripts/` | 硬件、Linux、应用构建和日常部署 |
| `sim/isp/` `sim/osd/` | ISP 与 OSD 仿真 |
| `docs/` | 门禁和进展 |
| `pc_viewer/*.py` | PC 端收流脚本。抓到的画面不入库 |

## 本机配置

复制模板并改成本机路径。`env.local.yaml` 不入库。

```bat
copy env.example.yaml env.local.yaml
```

| 键 | 含义 |
| --- | --- |
| `vivado` / `vitis` | 2020.1 安装目录 |
| `linux_build_dir` | WSL 里的 PetaLinux 工程目录 |
| `uart_console` | J7 控制台对应的主机串口 |
| `uart_menu` | J8 菜单串口对应的主机串口 |
| `board_ip` / `pc_ip` | 直连网段地址 |

SSH 自动化读取环境变量 `BOARD_HOST`、`BOARD_USER`、`BOARD_PASSWORD`。PetaLinux 镜像的默认账号以你生成镜像时的配置为准。

## 接线

| 接口 | 用途 |
| --- | --- |
| J7 | PS UART，Linux / 裸机控制台，115200 |
| J8 | PL UARTLite，菜单命令，115200 |
| HDMI | 1080p60 输出 |
| 相机座 | OV5640 / AV5641 |
| 网口 | 与 PC 直连，`10.0.0.0/24` |
| JTAG | 调试与恢复 |
| SD | 启动介质。开关拨到 SD |

禁止烧写 QSPI / eMMC。禁止写 `0xA0000008`。

网线直连时使用单独网段：

| 角色 | 地址 |
| --- | --- |
| 板子 | `10.0.0.10` |
| PC | `10.0.0.100/24` |

板子 MAC 使用示例地址 `00:0a:35:00:01:02`。本工程的 XSA 关闭了 SD0，Linux 根文件系统在 `mmc0` / `mmcblk0`。

## 重建

硬件：

```bat
scripts\build_hw.bat
```

脚本读取 `env.local.yaml`，创建 Vivado 工程、跑 OSD 仿真并生成 bitstream。随后 Export Hardware，把 `imgproc_top_ov5640.xsa` 放到 `vitis_project/`。

PetaLinux 与交叉编译（Ubuntu 18.04，已安装 PetaLinux 2020.1）：

```bash
bash scripts/build_linux.sh
bash scripts/build_app.sh
```

`scripts/build_linux.sh` 会调用 `linux/setup_petalinux.sh`，默认工程目录是 `$HOME/petalinux_projects/imgproc_qt`。可用 `PETALINUX_PROJ` 覆盖。生成物 `BOOT.BIN`、`image.ub`、`rootfs.ext4` 留在本机，不入库。

日常只更新应用：

```bash
bash scripts/deploy.sh
```

失败会切回上一版。回退裸机：继续用 `deploy_hdmi.bat` 和原来的 JTAG 流程。

## 控制界面

Qt 使用 `offscreen` 平台，画面写到 OSD 帧缓冲。当前控制入口：

1. SSH 登录板卡后运行 `ctl_client`，或向 `/run/imgprocd.sock` 发命令。
2. J8 菜单串口：`help` `status` `list` `get <id>` `set <id> <value>` `ui key up|down|left|right|ok|back|menu`。回复以 `OK` 或 `ERR` 开头。

J7 是 Linux 控制台，不是菜单串口。主机侧不要发送 `ui poll`，这会抢走界面事件。

## 当前状态

P2 自动门禁已通过。P3 / P4 已在板上看到帧号递增、OSD 菜单帧缓冲和 blend 欠载计数保持 0。HDMI 目视、J8 实测、NCNN 上板和长时间稳定性仍未关门。细节见 `docs/STATUS.md` 与 `docs/PROGRESS.md`。计划原文见 `PLAN_QT_UI.md`。

板上证据（日志、时序报告、截图、启动镜像）留在本机 `reports/`，不随仓库发布。

## 不在仓库里的内容

- 本机路径与串口号（`env.local.yaml`）
- 照片、HDMI/UDP 抓帧、framebuffer dump、房间照片
- Vivado cache、runs、`.xpr`、bitstream、XSA、ELF、PetaLinux 工程和 rootfs
- 带主机名或绝对路径的构建日志
- QSPI 烧写辅助脚本

`linux/meta-user/recipes-apps/imgproc-font/files/wqy-zenhei.ttc` 是文泉驿正黑，许可为 GPLv2。工程其余源码按 MIT 发布。

## 许可

MIT License，见 [LICENSE](LICENSE)。字体文件遵循其自身的 GPLv2 许可。
