# PLAN：imgproc_zynq4ev_hdmi 融合 Qt 界面、串口菜单控制、物品识别

基线仓库：`https://github.com/atw96/imgproc_zynq4ev_hdmi`（commit `2d6c761`）
硬件：ALINX AXU4EVB-P（XCZU4EV）+ OV5640/AV5641 + HDMI 1080p60
工具：Vivado / Vitis / PetaLinux **2020.1**（版本必须一致）

上板结果以 `docs/STATUS.md` 和 `docs/PROGRESS.md` 为准。性能数字均为目标值，以实测为准。

---

## 0. Agent 执行规约（先读）

1. 按 P0 → P7 顺序执行。每阶段的“门禁”全部通过才能进入下一阶段。P8 可选。
2. 在分支 `feature/qt-ui` 上工作，每过一个门禁提交一次。禁止 force push。
3. 维护 `docs/STATUS.md`：当前阶段、门禁结果、证据路径、阻塞项。新会话先读它。
4. 证据（日志、时序报告、截图）存 `reports/P<n>/`。没有证据不得标记通过；未实测项写“未验证”。
5. 同一问题连续 3 次修复失败：停止，写明假设、已试方法、下一步建议，交给人。
6. 遇到 `[人工]` 步骤时停下来等待确认，不得跳过。
7. 本机路径写在 `env.local.yaml`（不入库）：Vivado 路径、Linux 构建机、两个串口号、板子 IP。

**红线**
- 禁止写 `0xA0000008`（已知会挂死 AXI）。HAL 层全局拦截。
- 禁止烧写 QSPI / eMMC，只使用 JTAG 和 SD 卡。
- 保留现有裸机工程，作为回退路径。
- 时序门禁为 WNS ≥ 0 且 WHS ≥ 0。现有 `build_bit_hdmi.tcl` 负裕量也会出 bit，需自行检查。

---

## 1. 现状（来自源码）

| 项 | 现状 |
|---|---|
| 视频链路 | MIPI → ISP(PL) → DDR 三页缓冲 → `axi_vdma_hdmi` → subset converter → `v_axi4s_vid_out` → ADV7511 |
| 软件 | A53 裸机：`main.c` 初始化，`Hdmi_Service()` 轮询翻页、AWB、AE，`uart_cli.c` 命令行 |
| 帧缓冲 | `0x60000000 / 0x607E9000 / 0x60FD2000`，1920×1080×4，内存字节序 R,G,B,X；彩条页 `0x70000000` |
| 寄存器 | ISP CFG `0xA0000000`，IIC0(相机) `0xA0010000`，GPIO `0xA0020000`，CSI `0xA0030000`，ETH DMA `0xA0040000`，HDMI VDMA `0xA0050000`，IIC1(ADV7511) `0xA0060000` |
| PS | UART0 MIO42-43，GEM3 MIO64-77，**SD1 在 BD 中被关闭**，DDR 参数由单独脚本事后打入 |
| 串口硬件 | J7 = PS UART（控制台）；**J8 = PL UART（CP2102，当前未用）** |

## 2. 架构决策

| 决策 | 选择 | 理由 |
|---|---|---|
| 操作系统 | PetaLinux 2020.1（自带 Qt 5.13 系列） | 裸机跑不了本方案所需的 Qt |
| 视频通路 | 仍由 PL 完成，Linux 只控制 | 保住已调通的 60 Hz 输出，CPU 不搬视频 |
| 界面叠加 | 新增 OSD VDMA + PL 硬件 alpha 混合 | 无需 GPU 和 DRM 显示驱动 |
| Qt 技术 | Qt Widgets + QSS，软件渲染 | 不依赖 OpenGL，PC 上可离屏自动测试 |
| Qt 输出 | `offscreen` 平台渲染到 ARGB32_Premultiplied，再拷到 `/dev/fb0` | `linuxfb` 的透明背景不可靠，不使用 |
| 菜单串口 | J8 PL UART，AXI UARTLite，115200 8N1 | 与 Linux 控制台分开 |
| 识别 | 第一版 A53 + NCNN；DPU 放 P8 | ZU4EV 仅 128 个 BRAM36，现有 ISP 之上直接加 DPU 风险高 |

## 3. 总体架构

```
PL: MIPI→ISP→DDR(3页)→HDMI VDMA ─┐
                                 ├→ osd_blend → vid_out → HDMI
    DDR 0x71000000 → OSD VDMA ───┘

PS Linux:
  imgprocd  (C++，无 Qt)  硬件唯一所有者：初始化/翻页/AWB/AE/参数表/串口
     ▲  Unix socket /run/imgprocd.sock（每行一个 JSON）
     ├── imgproc-ui      (Qt) 画菜单、状态栏、检测框 → /dev/fb0
     └── imgproc-detect  (NCNN) 只读帧缓冲 → 发布检测框
```

界面或识别进程崩溃时，视频和串口不受影响。

### 仓库新增内容

```
files/sources_1/project/src/osd_blend.v    files/add_osd_uart_bd.tcl
sim/osd/            linux/{setup_petalinux.sh, meta-user/, system-user.dtsi}
sw/{common,hal,daemon,ui,detect}/          sw/CMakeLists.txt
tests/{sim,board}/  scripts/{build_hw,build_linux,build_app,deploy,smoke}.*
docs/STATUS.md      reports/
```

---

## P0 环境与基线复现

1. `[人工]` 接好：J7、J8 两根 USB、HDMI 显示器、相机、网线直连 PC、JTAG、≥16 GB SD 卡。
2. `[人工]` 装好工具。Vivado/Vitis 2020.1 沿用现有 Windows；PetaLinux 2020.1 用 Ubuntu 18.04（虚拟机或容器），磁盘 ≥100 GB，内存 ≥16 GB。
3. 全新 clone，依次跑 `create_project_ov5640.tcl` → `vivado_proj/scripts/apply_alinx_ddr_config.tcl` → `build_bit_hdmi.tcl`。
4. 把 DDR 参数并入 `create_bd_ov5640.tcl`，使一次建工程即正确。把脚本里写死的 `D:\Xilinx` 改为读配置。
5. 保存 utilization、timing、裸机启动串口日志到 `reports/P0/`。

**门禁**：干净 clone 可无 GUI 出 bit；`[人工]` HDMI 画面与现状一致；时序与资源基线已记录。基线 WNS 若为负，先报告。

## P1 硬件改造

新建 `files/add_osd_uart_bd.tcl`（仿照 `add_hdmi_vdma_bd.tcl`，由 `create_bd` 自动 source）。

1. **SD 卡**：开启 SD1，`PERIPHERAL_IO={MIO 46 .. 51}`，`SLOT_TYPE={SD 2.0}`，CD = MIO45。原脚本注释的冲突来自 `MIO 39..51` 选项覆盖了 UART0。其余 PS 项对照 ALINX 出厂工程。
2. **HP3**：开启 `S_AXI_GP5`，专供 OSD VDMA。不要挂 HP0（已有写帧和 HDMI 读）。
3. **OSD VDMA** `0xA0070000`：仅 MM2S，32 bit，1 个帧存，park 模式；后接深度 ≥2048 的 AXIS FIFO。
4. **AXI UARTLite** `0xA0080000`，115200。XDC：
   - `ui_uart_txd` → **AA11**（原理图 `PL_UART_TX`，B43_L9_P）
   - `ui_uart_rxd` → **AA10**（`PL_UART_RX`，B43_L9_N）
   - LVCMOS33。顶层 `imgproc_top_ov5640.v` 增加这两个端口。
5. **osd_blend** `0xA0090000`，插在 `axis_subset_converter_0` 与 `v_axi4s_vid_out_0` 之间，`pl_clk0` 域。
   - 视频 24 bit `{R,G,B}`；OSD 32 bit 预乘 `0xAARRGGBB`。
   - `out = sat(osd.rgb + video.rgb × (255 − a) / 255)`。
   - 必须每拍 1 像素（150 MHz 对 148.5 MHz 像素时钟，余量很小）。
   - 以 SOF 对齐；开关只在帧边界生效。
   - **OSD 缺数据、未启动、行帧错位时直通视频，绝不反压视频流**；丢弃 OSD 到下一个 SOF 后重同步。
   - 寄存器：`0x00 CTRL.enable`、`0x04 欠载/重同步计数`、`0x08 ID`。复位默认关闭。
6. 仿真 `sim/osd/`：alpha=0/128/255、随机反压、OSD 欠载、缺 SOF、行长错误、运行中开关。自检型 testbench。

**门禁**：仿真全过；时序达标；新资源报告已存；用裸机 ELF 回归 HDMI 画面无变化（OSD 关闭）；`[人工]` JTAG 写一张半透明测试图到 `0x71000000`，打开混合后显示正确；J8 回环收发正确。

## P2 PetaLinux

`linux/setup_petalinux.sh` 从 XSA 生成工程，全部配置脚本化，不手点菜单。

- **根文件系统**：EXT4 在 SD 第二分区（默认 initramfs 掉电丢失，必须改）。启用 SD0 eMMC 时 SD 卡通常是 `mmcblk1`，以实际日志为准。
- **bootargs**：`console=ttyPS0,115200 root=/dev/mmcblk1p2 rw rootwait clk_ignore_unused uio_pdrv_genirq.of_id=generic-uio`
  - `clk_ignore_unused` 和 fclk 节点缺一可能导致 PL 时钟或相机 24 MHz MCLK 被关。
- **内核**：`FB_SIMPLE`、`SERIAL_UARTLITE`、`UIO_PDRV_GENIRQ`、`I2C_CHARDEV`、`I2C_XILINX`。
- **rootfs**：`packagegroup-petalinux-qt`、中文字体（`ttf-wqy-zenhei`）、`i2c-tools`、ssh。SDK 需 `inherit populate_sdk_qt5`。
- **网络**：板子静态 `10.0.0.10/24`。GEM3 PHY 地址对照原理图和出厂 DTS。

设备树要点（地址按生成的 `pl.dtsi` 核对）：

```dts
/ {
  reserved-memory {
    #address-cells = <2>; #size-cells = <2>; ranges;
    video@60000000 { reg = <0x0 0x60000000 0x0 0x02000000>; no-map; };
    bars@70000000  { reg = <0x0 0x70000000 0x0 0x01000000>; no-map; };
    osd@71000000   { reg = <0x0 0x71000000 0x0 0x01000000>; no-map; };
  };
  framebuffer@71000000 {
    compatible = "simple-framebuffer";
    reg = <0x0 0x71000000 0x0 0x007e9000>;
    width = <1920>; height = <1080>; stride = <7680>;
    format = "a8r8g8b8";
  };
};
```

- ISP CFG(`0xA0000000`，BD 外部端口，需手工加节点)、GPIO、两个 VDMA、osd_blend → `generic-uio`。
- CSI RX、ETH DMA 节点 `status="disabled"`，避免内核驱动复位正在工作的 IP。
- 两个 AXI IIC 保留内核驱动；**不要**添加 ADV7511 节点，由 daemon 经 `/dev/i2c-*` 配置。

**门禁**：SD 启动到登录；ssh 通；`/dev/fb0`、`/dev/ttyUL0`、两个 i2c、各 UIO 齐全；`i2cdetect` 看到相机 0x3C 和 ADV7511 0x39；重启 5 次均成功。`[人工]` 首次制卡和拨启动开关。

## P3 imgprocd（移植裸机固件）

1. **尽量复用**：`pl_isp.c`、`ov5640_sensor.c`、两个 `.inc` LUT、ADV7511 初始化表、`hdmi_vdma.c` 逻辑。在 `sw/hal/compat/` 写 `xil_io.h`、`sleep.h`、`xil_printf.h` 等垫片；重写 `pl_iic_ov5640.c`（i2c-dev + GPIO）。
2. 初始化顺序和默认值照抄 `main.c`：手动曝光 1770 行 / 增益 280，gamma 2.2，WB 1045/1024/1140 锁定，AE 112/100，Bayer phase 2，src=bilat。
3. 翻页：读 `0xA0000214`，`frm=st&0xFFFF`，`wr_page=st>>30`，显示 `(wr_page+2)%3`；约 2 ms 轮询，`SCHED_FIFO`，绑核 0。
4. 保留区是非缓存映射，**只做对齐访问**，禁止直接 `memcpy` 非对齐数据。
5. **参数表是唯一数据源**：id、类型、范围、默认值、读写函数、所属页面。UI、串口、配置文件都从它生成。
6. `--sim` 后端：内存假寄存器 + 测试图，可在 x86 上运行。

| 参数 id | 范围/取值 | 底层接口 |
|---|---|---|
| `exp.mode` / `exp.lines` / `exp.gain` | manual（默认）, auto | `Ov5640_Set*Exposure`（auto 有“画面发灰”记录，标注实验） |
| `ae.target` | 0–255 | `PlIsp_AeSetTarget` |
| `wb.mode` / `wb.r,g,b` | lock, gray, ref / 0–4095 Q10 | `PlIsp_AwbMode`, `SetWbGains` |
| `color.sat` / `color.ccm` | 0–4095 / cal, id | `SetSat`, `LoadCcmCal` |
| `tone.curve` / `black.level` | 22, srgb, fit, off / 0–8191 | gamma LUT, `SetBlackLevel` |
| `nr.on` / `nr.sigma` | bool / 1–255 | bypass bit7, `LoadBilatSigma` |
| `sharp.on` / `sharp.gain` | bool / 0–4095 | bypass bit6, `SetEnhGain` |
| `lsc.on` | bool | `LscEnable` |
| `eng.src` / `eng.bayer` / `eng.bars` | 工程模式 | `SetDbgSrc`, `SetBayerPhase` |

不要在界面开放 NV12 输出格式，HDMI 链路是 RGB。

**门禁**：板上开机自动出图；旧命令（`help status wb ccm exp stats sreg ...`）经 J8 行为一致；连续运行 1 h 无 VDMA 错误、无撕裂（`[人工]` 目视）；`--sim` 单元测试全过。

## P4 Qt 界面

### 布局（1920×1080，视频全屏，界面浮在上面）

```
┌──────────────────────────────────────────────────────────────┐
│ 型号  1920×1080  30fps │ 识别:开 5目标 │ 温度  存储  时间   │ 64px
├────────┬──────────────────────────────────┬──────────────────┤
│ 预览   │                                  │ 图像             │
│ 识别   │        实时视频 + 检测框         │ 白平衡    锁定 ▸ │
│ 图像   │                                  │ 饱和度  ━━●━━    │
│ 相机   │                                  │ 降噪        开   │
│ 图库   │                                  │ 锐化    ━●━━━    │
│ 设置   │                                  │ 恢复默认         │
│ 160px  │                                  │ 520px            │
├────────┴──────────────────────────────────┴──────────────────┤
│ ↑↓ 选择   ←→ 调节   Enter 确认   Esc 返回                   │
└──────────────────────────────────────────────────────────────┘
```

### 页面

| 页面 | 内容 |
|---|---|
| 预览 | 默认页，隐藏导航和侧栏；冻结画面、抓拍 |
| 识别 | 开关、置信度、NMS、类别筛选、分类计数、ROI、出现指定目标时报警 |
| 图像 | 白平衡、色彩、gamma、黑电平、降噪、锐化、LSC |
| 相机 | 曝光模式、行数、增益、AE 目标 |
| 图库 | 缩略图、查看、删除（删除需二次确认） |
| 设置 | 中/英、网络、时间、菜单隐藏时间、用户预设 1–3、导入导出、恢复出厂、版本与状态 |
| 工程模式 | 密码进入：数据源、Bayer 相位、彩条、寄存器读、日志 |

### 视觉与交互规范

- 面板 `#1C1F22` 85% 不透明；主文字 `#F2F2F0`；次文字 `#A8ADB3`；焦点 `#FFB000`；正常 `#3CC47C`；报警 `#E5484D`。
- 字号 22 / 28 / 36 px，行高 64 px。所有颜色和尺寸集中在 `theme.qss` + `theme.h`。
- 没有鼠标：任何时刻必须有且只有一个焦点，3 px 琥珀色框。
- 调节即时生效；`Esc` 撤回未确认的值；危险操作默认焦点在“取消”。
- 30 s 无操作收起菜单；报警和错误提示不自动消失到不可见，需在状态栏保留标记。
- 出错文字说明原因和处理办法，例如“相机无响应，请检查 FPC 排线后选择重新初始化”。

### 渲染实现

- `QT_QPA_PLATFORM=offscreen`；根控件 `setFixedSize(1920,1080)`（不要用全屏，离屏默认屏幕尺寸很小）。
- `OsdPresenter`：收集脏区域，最高 30 Hz 把脏区 `render()` 到 ARGB32_Premultiplied 图像，逐行拷到 fb0。渲染期间忽略自身触发的 Paint 事件。
- 首帧清为全透明并写完后，才让 daemon 打开 `osd_blend`。
- PC 模式：把同一张图叠到测试画面上输出 PNG。

**门禁**：PC 离屏截图覆盖全部页面并与基准图比对；中文无方框；板上透明区能看到视频；方向键响应 < 150 ms；界面全开时视频不掉帧；`kill -9` UI 后视频不中断且 UI 自动重启。`[人工]` 审一次界面观感后冻结基准图。

## P5 串口控制协议（J8，115200 8N1，UTF-8）

**按键**（终端里直接用）：`↑↓←→` 导航/调节；空行 `Enter` 确认；`Esc` 返回（等 50 ms 区分转义序列）；`Tab` 在导航栏和侧栏间切换。
**命令**（输入文字后回车）：

```
ui key up|down|left|right|ok|back|menu
ui goto <preview|detect|image|camera|gallery|settings>
ui state                    → OK {"page":...,"focus":...,"value":...}
ui shot [path]              保存界面截图
list [group] | get <id> | set <id> <value>
detect on|off|status | detect conf <0-1> | detect class <name,...|all>
detect stream on|off
freeze on|off | capture
cfg save|load <1-3> | cfg reset
help | ver | status
（保留原 uart_cli 全部命令；取消单字符热键 0-3/c，避免与输入冲突）
```

回复：`OK ...` 或 `ERR <code> <说明>`。异步事件以 `@` 开头：

```
@FOCUS 图像/饱和度=1024
@DET person 0.87 412 230 180 420
@ALARM person
```

每次焦点或值变化都发 `@FOCUS`，这样不看屏幕也能操作，测试脚本也能断言。

实现：daemon 持有串口，行缓冲有长度上限，非法输入只返回 `ERR`；导航事件转给 UI，UI 回传焦点路径。

**门禁**：`tests/sim` 用 PTY 虚拟串口走完所有页面；板上 `tests/board` 用 pyserial 复跑；随机字节灌入 10 min 进程不崩溃；所有参数 set 后 get 一致，越界返回 ERR。

## P6 物品识别

1. NCNN 用 PetaLinux SDK 交叉编译。模型首选 **NanoDet-Plus-m 320**（Apache-2.0），备选 YOLOX-Nano。YOLOv5/v8 官方实现是 AGPL，商用前需评估。
2. 默认 COCO 80 类，附中文类名表。自定义物品需另行采集训练，模型目录做成可替换。
3. 取帧：读已写完的页，对齐读取并隔点缩到 320×180，再 letterbox 到 320×320。读取前后帧号差 ≥2 则丢弃。
4. 绑核 2–3，2 线程。检测框经 daemon 发给 UI，坐标统一为 1920×1080。超过 500 ms 的旧框清除。
5. 取帧耗时 > 20 ms 时，增加小内核模块做可缓存映射 + invalidate。
6. 抓拍/冻结：写 OV5640 `0x4202=0x0F` 停流，等 2 帧，读当前显示页存 JPEG，再写 `0x00` 恢复。

**门禁**：固定图片集在板上和 PC 上结果一致（框 IoU > 0.9）；实时 ≥5 fps（目标）；识别开启时视频 60 Hz 正常、按键仍 < 150 ms；停流/恢复 100 次无错位；30 min 内存不增长、SoC 温度记录在案。

## P7 部署与验收

- `scripts/build_hw` → `build_linux` → `build_app` → `deploy` → `smoke`，每个脚本失败即非零退出。
- 应用装到 `/opt/imgproc/releases/<git-sha>/`，`current` 软链切换；smoke 失败自动切回上一版。
- 日常只 scp 应用，不重做镜像。改 bit 时先备份 `BOOT.BIN`。若板子起不来，停下请人用读卡器或 JTAG 恢复。
- 开机启动脚本带进程守护；顺序 daemon → UI → detect。
- 配置写入用“临时文件 + rename”；损坏时回默认值。抓拍存 `/data/captures`，满 90% 提示。
- 更新 README：接线、构建、部署、串口命令、回退方法。

**最终验收**
- [ ] 干净 clone 按 README 能重建 bit、镜像、应用
- [ ] 冷启动 30 s 内（目标）出图和界面
- [ ] 全部菜单可只用串口操作
- [ ] 识别、抓拍、预设、恢复出厂可用
- [ ] 断电重启 20 次，参数保持、无启动失败
- [ ] 8 h 连续运行无崩溃、无 VDMA 错误
- [ ] `reports/` 证据齐全

## P8（可选）DPU 加速

仅当 P7 通过且帧率不够时做。先出资源评估，经人确认后实施：DPUCZDX8G + Vitis AI 1.2（对应 2020.1），从 B512/B800 起，优先用 URAM；需重新量化编译模型。时序或资源不过则保留 CPU 方案。

---

## 附：风险速查

| 现象 | 先查 |
|---|---|
| Linux 下读 PL 寄存器整机挂死 | PL 时钟被关、bit 未加载、写过 0x08 |
| `bus error` | 对非缓存区做了非对齐访问 |
| HDMI 黑屏 | ADV7511 I2C、像素时钟、VDMA SR |
| 开 OSD 后画面抖动或消失 | blend 反压了视频、HP 带宽、FIFO 过浅 |
| 界面背景不透明 | 图像格式、预乘 alpha、QSS 根背景 |
| 相机探测失败 | GPIO 复位极性、24 MHz MCLK |

## 附：需要人确认的默认假设

1. 识别对象为通用 COCO 80 类。
2. 只做抓拍，不做录像和网络推流（原裸机 UDP 出图在 Linux 版中暂不提供）。
3. 操作方式只有串口，不接鼠标和触摸屏。
4. 界面默认中文。
