# 维护与验证

硬件配置、可替换的软件包和验证镜像分别维护。设备模块只设置硬件所需默认值；桌面、用户、语言和磁盘策略放在 `configurations/` 和 `images/`。板级设备树由 SunUEFI 的 Linux 补丁序列维护。Kbuild 从 `arch/arm64/boot/dts/qcom/sm8750-xiaomi-piano.dts` 及其音频、电池和相机 DTSI 编译设备树。实际 RAM 范围与 DDR 元数据由 SunUEFI 使用本次 ABL 的引导数据动态回填。

从旧配置迁移时，删除 `hardware.xiaomi.piano.memoryGiB` 设置；将旧的 `gnome-24gb-image` 构建名改为 `gnome-image`，`piano-24gb-gnome` 配置名改为 `piano-gnome`。已有 NixOS 分区不需要为此重建。

## 来源

`flake.lock` 固定 nixpkgs 和 `project-sunuefi`。内核、固件和 BSP 等包的其他源码由各包定义固定提交与 SHA256。

各软件包额外应用的补丁、用途和启用条件见[用户态补丁清单](userland-patches.md)。

- nixpkgs 提供 NixOS、GNOME、systemd-boot 和常规用户空间。
- Linux 7.3.10 使用 kernel.org 的官方发布包。Nix 缓存未命中时，先从中科大镜像下载，失败后使用 nixpkgs 的 kernel.org 镜像列表。配方校验 SunUEFI 的基线提交、发布包摘要和解包后的源码树，再按 `series.json` 的顺序和 SHA256 应用补丁。Iris 的解码顺序、缓冲池、去块滤波、错误时间戳和未显示帧回收补丁均由该序列提供。NixOS 在序列末尾应用 SCMI 策略补丁，默认启用 CPU boost。
- SunUEFI 提供内核补丁、设备树、BSP 代码、UCM、固件覆盖清单和设备树校验工具。
- debian-piano 提供板级初始化和音频拓扑构建来源；piano-firmware 提供设备固件。
- AudioReach 提供音频拓扑源码。

当 Project-SunUEFI 的调音清单包含 `dax_url` 时，BSP 会结合原厂 ACDB 和 `dax-default.xml` 构建横屏扬声器拓扑。切换到这一代系统前，先更新支持 `foursemi-re25` 的 SunUEFI。固件从本机只读获取四颗扬声器的电阻，校准数据不随软件包分发。缺少校准时内核会停止启动这条外放通路，可从启动菜单选择升级前的系统代际恢复播放。

横屏调音采用模式 15 的四路输出矩阵。WirePlumber 从同一份 BSP 加载扬声器规则和音量策略，按实际播放音量更新 `DAP Playback Level`。PipeWire 负责调节 PCM 音量，四路功放增益保持 243。播放时可用 `amixer -c Pro cget "name='DAP Playback Level'"` 查看预增益，每单位为 1/16 dB。

使用 `nix flake update project-sunuefi` 可单独更新 Project-SunUEFI。内核基线改变时，还要在 `packages/kernel/default.nix` 核对基线提交、归档和解包后的哈希。测试本地改动时，可在构建命令里临时覆盖来源。内核、设备树和 NixOS 模块共用本次指定的源码。

```sh
nix build .#kernel --override-input project-sunuefi git+file:///path/to/Project-SunUEFI
```

从另一个 flake 构建时，在 `project-sunuefi` 前加设备 flake 的输入名。例如 `nixos-config` 中使用 `--override-input xiaomi-piano/project-sunuefi git+file:///path/to/Project-SunUEFI`。已有的下游锁文件需先更新 `xiaomi-piano` 一次。之后的临时覆盖会保留锁文件。Git 来源只包含已由 Git 跟踪的文件，新增源码先用 `git add` 纳入。构建输入会排除 `vendor/piano/backups`。

本仓库的 Nix 配置使用 MIT 许可。被引用的内核、BSP、字体及固件分别遵循其原许可；专有固件不因通过 Nix 获取而改变许可。包会保留相关许可文件，不将构建产物提交到仓库。

## 启动与硬件边界

systemd-boot 按标准 BLS 启动项加载 Linux EFI stub、initrd 和设备树，命令行指向对应的 NixOS 系统。模块沿用 NixOS 的 `hardware.deviceTree.dtbSource` 默认值，启动项从本代内核的 `dtbs/qcom/sm8750-xiaomi-piano.dtb` 取文件。离线 ESP 通过 SunUEFI 的 `fdt_info` 检查设备树结构、机型和空启动参数，内核命令行由启动项提供。

单独运行 `nix build .#device-tree` 会构建或复用 `.#kernel`，导出 `piano.dtb` 和含 SHA256 的 `manifest.json`。自定义内核也需要提供上述板级 DTB。升级时请移除指向旧版 `piano.dtb` 的手动设置，让系统按代际选择文件。

SunUEFI 在 SEC 阶段依据本次 ABL 的内存表建立 EFI 描述，并通过标准设备树修正协议回填 RAM 范围、DDR 元数据、面板和 Gunyah 参数。内核 EFI 启动按 EFI 内存图接收 RAM，固件在 `ExitBootServices` 时完成硬件退出。静态设备树和编译检查均不能替代实际容量与高地址内存验证。

ESP 使用 512 MiB FAT32、4096 字节逻辑扇区和 `SUNUEFI_ESP` 标签，目标是已有的 `sunuefi_esp` 分区。`loader/entries/nixos-*.conf` 使用 `linux`、`initrd`、`devicetree` 和 `options`；载荷使用 nixpkgs systemd-boot 模块的 `/EFI/nixos/<store 名称>-<文件名>.efi` 平铺布局。初始离线 ESP 从系统的 `boot.json` 及其设备树扩展生成入口；后续更新、代际选择和清理完全使用 NixOS 自带的 systemd-boot 模块。本项目不构建 UEFI 固件或 Android 模块。

验证镜像统一通过 `gnome-image` 构建，一个 `result/` 只提供 `root.sparse.img` 和 `esp.sparse.img`。root 复用 nixpkgs `make-ext4-fs.nix` 生成的文件系统，按实际内容确定大小，首次启动时扩展到已有分区；打包阶段不再复制 raw root 或二次调整容量。两份镜像统一使用 `img2simg` 转换。启动载荷和读回校验所需清单只作为内部构建输入，ESP raw 文件在临时目录生成。镜像打包保留启动载荷的基本架构和格式检查，读回验证 FAT32 中的启动文件，并将 ESP 稀疏镜像展开后逐字节比较；运行时由标准模块消费每代 bootspec，`nixos-rebuild` 会连同设备树一起更新启动文件。

标准 EFI 启动需要 SunUEFI 提供完整 RAM/保留区的 EFI 内存描述、设备树修正协议和标准内核退出处理，systemd-boot 的音量键导航还需要扩展输入协议。所需核心由固定来源对应的 SunUEFI 引导助手交付，更新 NixOS 源码或 ESP 不会替代固件更新。使用前的固件更新步骤见[安装说明](install.md)。内核、initrd 和 DTB 独立加载，受 FAT32 单文件及 ESP 容量约束；不再使用 Android boot 容器的 16/128 MiB 限制。验证配置保留完整的 nixos-unstable systemd initrd 和 XZ 压缩。

initrd 只包含根文件系统所需驱动及其依赖，由标准 udev coldplug 自动加载；stage2 使用同一套普通 modalias 机制。设备树表达时钟、电源域、GPIO 和 IOMMU 关系，驱动通过延迟探测等待资源。本项目不再修改 `80-drivers.rules`、设置板级模块黑名单或用专用服务加载存储、显示、键盘、声卡和无线模块。UFS 的供电、GPIO215 复位和独立 ICE 由设备树描述。`piano-platform.config` 打开 `SCSI_UFS_CRYPTO`，initrd 包含 `qcom_ice`、`ufs_qcom` 及 UFS PHY。板级 DTS 禁用会阻止互连同步的 QCE，UFS 仍使用 ICE。

设备树优先为 Linux 预留 256 MiB CMA，再分配 FastRPC 堆。蓝牙的 UART14 固定为 `serial0`。升级后应检查 CMA、蓝牙、11 个并行 CDSP 会话和 UFS 读盘及挂起恢复。

内核在 identity 映射附着前后检查实际 SMMU 路由与上下文；实际 DMA 请求设备的 `iommus` 或 `iommu-map` 配置失败时直接拒绝探测，不降级到无 IOMMU 的 DMA；PCI 主桥本身不使用描述下游请求设备的 `iommu-map`。控制器在启用 PHY 前通过标准 PCI 电源控制接口完成端点供电；供应者未就绪时由延迟探测等待。Adreno 的 GPU、GMU 通过标准延迟附着机制保留初始状态，在驱动分配缓冲区之前同步建立自己的分页域；附着失败会阻止对应驱动初始化。

蓝牙电源序列尚未就绪时保留 `-EPROBE_DEFER`；没有 OF compatible 的 RPMsg 通道使用标准通道别名加载驱动。CPU boost 在 Piano 的 SCMI cpufreq 驱动注册时默认启用，沿用原有 thermal 和 QoS 限制。MCA 是板载电源端点的唯一驱动，内核排除匹配同一 GLINK 端点的 BATTMGR；充电参数通过标准 modprobe 配置提供。

默认启用 MiPPS 认证与 SC8541 电荷泵直充，由内核按 PPS 电源能力、电芯温度和电压决定是否进入直充。直充输入电流目标上限为 4 A，两电芯合计充电电流目标上限为 8 A，仍受温控和电源能力限制。挂起先确认电荷泵停止，恢复后重新检查充电条件；拔线会清除固件认证状态。内核同时提供电荷泵硬件看门狗和软件超时保护，无需额外用户态服务。

ASoC 处理声卡组件的延迟探测，DRM 管理显示、面板和背光，键盘驱动自行完成上电、固件与 HID 注册。ADSP 由内核 remoteproc 按设备树自动启动。GLINK 和 GPR 驱动通过内核设备别名加载。USB 调试服务等待 Type-C 的设备角色就绪。手指和触控笔由内核直接提供标准输入。BSP 安装 BOE、CSOT 两套笔校准到固件目录，libwacom 识别 SPI 数位板。蓝牙服务使用带 SunUEFI 补丁的 BlueZ 5.88，先读取未缓存的 PnP ID，再注册 HID 设备，让内核识别触控笔型号。显式设置 `hardware.xiaomi.piano.pen.enable = true;` 后，触摸屏驱动绑定时由 udev 启动 `piano-touch`，通过 BlueZ 初始化触控笔。蓝牙使用内核注册的本机地址，USB configfs 与 Type-C 插拔继续由原有服务处理。

相机和视频设备沿用普通 modalias 与延迟探测。CAMSS 和 Iris 在内核中选择 DMA 映射域；不再由启动脚本修改 IOMMU group。`v4l2loopback` 随同一代内核构建，常驻 C 程序 `piano-camerad` 负责传感器曝光、白平衡、对焦和 ISP 输出，向 PipeWire 发布前后摄像头；应用关闭后停止采集。服务以 root/video 运行，控制 socket 只供 video 组访问。WirePlumber 隐藏内部 CAMSS 入口，避免同时出现原始 ISP 与对外摄像头。

相机包直接构建共享的 C/Make 与 Rust 全幅转换代码。后摄支持 3840×2160/60 fps；8160×6120 全幅 RAW10 经软件转换输出，当前平板约 0.4 fps。`piano-camera-ctl capture rear --flash --output photo.jpg` 提供后摄 PIX 模式的同步 JPEG 拍照；前摄和全幅 RDI 不接受闪光请求，普通视频应用不会自动调用该功能。完整模式表与时序限制见[共享相机说明](https://github.com/slwyts/Project-SunUEFI/blob/4e3a010961a470e64f4d12f0a7d8ffc217fb7b36/docs/devel/hardware/camera-controls.md)。

SM8750 的 TFE PIX 驱动按 256 字节对齐行跨度，保证 Y、UV 平面和硬件地址单位一致；虚拟摄像头报告当前画面的裁剪边界和默认尺寸。共享的 v4l2loopback 补丁为旧版 Chromium 和 Electron 枚举离散分辨率，保留列表外的直接 V4L2 协商。独立 PipeWire 包回补首选格式转换、稳定重协商及缓冲区回收锁顺序修复，并在交给 GStreamer 下游前复制借用的 `MemPtr` 数据，避免格式切换移除映射后仍访问旧帧；FD-backed 缓冲区保留共享路径。PipeWire 与 WirePlumber 服务共用打过补丁的 PipeWire 包。会话通过 `GST_PLUGIN_PATH_1_0` 加载同一包中的 GStreamer 插件，格式不兼容时插件向应用报告协商失败。GTK 和应用仍使用 nixpkgs 的原始包。

视频编解码使用 nixpkgs 的 FFmpeg 和 Qt Multimedia。设备模块通过 `hardware.graphics.extraPackages` 安装 Radxa 的 `qcom-va-driver`，libva 根据 DRM 驱动名 `msm` 加载它。支持 VA-API 的应用通过此驱动访问 Iris，例如用 mpv 的 `hwdec=vaapi` 播放，或用 FFmpeg 的 `h264_vaapi` 编码。Chromium 的直连 V4L2 后端也可使用 Iris。

从 `nix shell .#ffmpeg` 迁移时，改用 nixpkgs 的 `ffmpeg`，解码选择 VA-API，编码选择 `h264_vaapi` 或 `hevc_vaapi`。Radxa 驱动在同一解码上下文中遇到分辨率变化时需要应用重新创建上下文。硬编写入 MKV 时，可先按 [Radxa 的说明](https://github.com/radxa-pkg/qcom-va-driver#usage) 输出码流，再封装。

当前媒体设备树会同时启用 CAMCC、CAMBIST；同 SoC 的显示灭屏复位报告尚无确定驱动修复，不能用仅枚举出摄像头来代替采集与灭屏恢复验证。[上游原始报告](https://lists.openwall.net/linux-kernel/2026/10/12/599)

## 显示、传感器与无线身份

MSM 使用驱动默认的单个 DRM 设备提供 GPU 渲染与 KMS 显示。Mesa 26.3.2 已能识别 Adreno 830v1。SunUEFI 的 NixOS 补丁处理 Vulkan 显示枚举，并让 Turnip 根据每批细分绘制的大小限制缓冲区，避免越界写入。Freedreno 的 framebuffer fetch 补丁在 A7xx 及更新 GPU 上同步 GMEM 颜色载入或快速清除与后续着色器读取，避免读到旧像素。

GNOME 的内屏 HDR 使用标准 DRM 输出路径。Mutter 根据内核的 EDID／DisplayID、BT.2020 色彩空间和 HDR metadata 属性选择 PQ 输出，负责应用色彩转换、线性合成与面板峰值范围内的色调映射。DPU 使用 IGCv5 解码 PQ 或 Gamma 2.2，经 Gamut v4.3 完成 BT.2020 到 P3-D65 及原厂面板校准，再用 GCv2 转成面板的原生编码；DSI／DSC 保持十位传输。

两份面板校准由 SunUEFI 的 `vendor/firmware/piano-display/manifest.json` 固定来源和摘要，通过固件包安装到 `lib/firmware/qcom/sm8750/piano-{boe,csot}-display.bin`。内核按实际面板 compatible 加载并校验数据，成功后才开放 HDR 属性；缺失或无效时继续普通 SDR 显示。峰值和黑位来自原厂模型，不是逐台光度测量。

GNOME 沿用 nixpkgs 的 Mutter 和显示设置，不再安装面板专用 ICC 或覆盖其输出转换。显示亮度、HDR 参考白和 SDR 内容亮度使用标准 Mutter 策略；硬件输出校准不会接管合成器的色调映射。切换内核后应检查 HDR 开关、灰阶与彩色图、窗口和全屏切换、亮度及参考白调整，并保存活动 DRM 属性和日志；旧软件转换路径的测试结果不代表当前路径已通过同样检查。

SM8750 设备树为 MDSS 提供 `mdp0-mem` 和 `cpu-cfg` 路径。DPU 沿父 MDSS 取得这些路径，通过现有 RPMh/BCM 驱动申请显示带宽。显示仍提供七档固定刷新率。连续 VRR 还需要面板允许的逐帧周期范围、双 DSI AVR 同步及 DRM 驱动实现；原厂 P81 的固定 DFPS 列表不能替代这些条件：原厂 120/60、90/50/48/30、144 分属三组时序和 DDIC 配置，不能把全局最低的 30 Hz 当作 120 Hz 时序的连续下限。[原厂 P81 配置](https://github.com/MiCode/vendor_qcom_opensource_display-devicetree/blob/cc4e65ad4bd54e26b60f5a8ee76bbc3cca6821b9/display/dsi-panel-p81-35-02-0b-dualdsi-dsc-lcd-video.dtsi)

GNOME 的节能、平衡、性能三档由 NixOS 原生的 TuneD 服务及其 PPD 兼容服务提供，CPU/GPU 策略直接复用锁定 SunUEFI 源码中的 `piano-*` profile。没有已保存选择时回退到平衡，后续保留用户选择。三档调整 CPU/GPU 频率上限，不代替系统挂起。

设备模块通过 `/etc/machine-info` 声明真实 `CHASSIS=tablet`，保留 Gunyah 的虚拟化信息，避免 GNOME 把平板按虚拟机电源策略关机。`modules/piano/gnome.nix` 将用户会话和 GDM 登录页的电源键动作设为 GNOME 原生的 `suspend`。短按电源键通过 logind 挂起系统；仅熄屏而系统仍运行时也执行这一动作。成功恢复后，GNOME 会暂时忽略电源键，避免唤醒时上报的同次按键再次触发挂起。

同一模块按外部供电区分自动挂起策略：插电时 `sleep-inactive-ac-type=nothing`，保留原有的自动熄屏和锁屏时间；电池供电时 `sleep-inactive-battery-type=suspend`。logind 的 `HandleLidSwitchExternalPower=lock` 让插电合盖只锁屏，`HandleLidSwitch=suspend` 保留电池合盖挂起。`MemorySleepMode=deep` 指定真正挂起时的内存休眠方式；电源键和菜单仍可请求挂起。USB-C 温度监控要求已确认拔线才能进入挂起，插着 USB-C 线或连接状态不明时，内核会拒绝本次挂起。

GNOME 设置仅在识别到 Gunyah 主域 VMID 3 时隐藏通用的 `vm-other` 行。GNOME Shell 51.1 已回补重复锁屏时的 D-Bus 应答，并在准备睡眠时结束未完成的锁屏动画。合盖使用 GNOME 和 logind 的标准路径。启动或显示配置变化后的短暂保护窗口，以及连接外接显示器时的合盖抑制均保持原样。GDM 登录页不接收 logind 的合盖锁屏广播，插电合盖后仍按其普通闲置时间熄屏。

系统挂起独立于屏幕灭屏。PCIe 在 PHY 和控制器时钟均已开启后完成 RC／PHY 复位，再启动 PHY 并配置 PARF。挂起时先停止 PHY，再撤销控制器、PHY 和端点资源；PMIC GLINK altmode worker 使用上游的 freezable workqueue 修复，避免在设备恢复前访问 Type-C 硬件。该修复不覆盖 UCSI 到 DWC3 的同步角色通知路径。调试闹钟应按 `/sys/class/rtc/rtc*/name` 选择 `rtc-pm8xxx` 对应设备；清醒状态的闹钟中断不能证明 deep 挂起能恢复。[上游 GLINK 修复](https://github.com/torvalds/linux/commit/c7c56b6ec077cb96657494b8c18c2c78625035b1)

传感器使用 FastRPC、libssc 和标准 SensorProxy。导入程序读取 GPT 活动槽位，通过 liblp 校验 super 元数据，再建立只读 ODM/vendor 映射、只读挂载 persist 并复制同机配置与校准数据。FastRPC 设备就绪后启动配置导入和 sensors PD，随后启动 SensorProxy。`hardware.sensor.iio.enable = false` 关闭整条 SSC 服务链；板载 SSC 不使用内核未提供的 `hid-sensor-hub`，只对该 initrd 模块作逐项排除，其余缺失模块仍会阻止构建。

传感器无应答时，旧版 libssc 会反复检查 GLib 主循环，占满一个 CPU 核。共享补丁让 libssc 在调用者的主上下文中阻塞等待，并给启动确认设置 10 秒超时。iio-sensor-proxy 异步启动测量，启动成功后最多再等 10 秒取得首帧。超时会向等待认领的 D-Bus 客户端返回错误，客户端可以重试。上机可用 `monitor-sensor --accel --light` 检查方向和照度，退出后再次运行以验证重新认领。另在空闲时相隔 10 秒读取两次 `systemctl show iio-sensor-proxy -p MainPID -p CPUUsageNSec`，同一进程的 CPU 时间若增长接近 10 秒，即接近占满一核。

GNOME 负责旋转显示和触控、笔输入坐标；不另设旋转守护程序。自动旋转需要未锁定方向、有效加速度计和内置屏幕，并遵循 GNOME 的触摸模式策略：Nanosic 键盘 MCU 的持久输入设备把 `keyboard_attached` 转为标准 `SW_TABLET_MODE`，取下键盘为平板模式，装回后退出。键盘和触控板的 HID 设备移除时，这个模式开关仍保留。

触摸控制器在普通手指模式下静置后降低扫描频率。内屏关闭后，磁吸键盘可以休眠，WN8030 通过 GPIO97 唤醒平板并恢复背光和触控板设置。比较熄屏功耗时应同时记录键盘背光和 USB 连接状态。

键盘背光和麦克风指示灯通过 LED class 随键盘连接状态注册和移除，驱动保留请求亮度，包括关闭状态。GNOME 设置守护进程 51.1 在键盘插拔或 UPower 重连时刷新背光亮度和上限。读取暂时失败时保留上次有效值，亮度为零时仍可调节。只有最后一个背光设备移除或 UPower 离线时，GNOME Shell 才隐藏调节控件。

指纹通过原生 QTEE 客户端和 libfprint 平台驱动接入标准 fprintd、GNOME 账户设置及 PAM，支持 Linux 独立录入、持久保存、验证、删除和取消。签名 TA 与模型按共享清单校验，供客户端读取的副本保留未压缩形式。原生实现使用独立的 Gatekeeper UID、凭据和模板，状态保存在 `/var/lib/piano-goodix/<LinuxUID>/`，不读取或复制 Android 指纹模板。独立凭据的建立与授权录入使用原厂 Keymaster 和真实 HAT；RPMB 与 Android 共用，Linux UID 隔离不代表独立的物理安全存储。硬件访问由标准 fprintd 管理，GNOME 验证配置关闭 SSH 的指纹认证，保留密码登录。协议和存储边界见[共享指纹实现说明](https://github.com/slwyts/Project-SunUEFI/blob/4e3a010961a470e64f4d12f0a7d8ffc217fb7b36/docs/devel/hardware/led-ir-fingerprint.md)。

板载无线驱动没有取得有效 MAC 时会随机生成地址。启用 NetworkManager 的系统默认使用其标准 `stable` 地址策略，让同一连接配置在保留 NetworkManager 身份数据时跨重启保持地址；连接配置中明确填写的原厂地址优先。蓝牙公共地址由 UEFI 从只读原厂数据取得，经标准 `local-bd-address` 设备树属性交给内核；原厂地址不可用时，固件可从 SoC 身份派生稳定地址。内核通过标准接口将地址提供给 BlueZ，Linux 不再读取 persist 或通过 MGMT 改写控制器地址。

FM19511 是供手机读取的 NFC 标签。内核的 `/dev/ndef0` 默认仅供 root 访问，原始存储通过 NVMEM 提供，射频事件使用 Counter。系统启动和蓝牙初始化均保留标签原有内容。手机感应位置及操作步骤见[上游说明](https://github.com/slwyts/Project-SunUEFI/blob/f79bf2d268ea88f1a31cdbccd78ba75664a0c056/docs/devel/hardware/bluetooth.md#从-linux-读写-fm19511)。

板载 WLAN 的系统挂起策略来自 SunUEFI 的共享 `linux/configs/piano-sleep.config`。NixOS 在构建时核对最终内核配置。设备树为无线模块配置 GPIO18（`wcn_sw_ctrl`）和 GPIO19（`wcn_sw`），并为 VideoCC 提供 `bi_tcxo_div2`、`bi_tcxo_ao_div2` 和 `sleep_clk` 三路时钟。

共享内核在 Piano 空闲时释放 QUP2 的常驻带宽投票，并保留设备树指定的 RPMh 稳压器初始模式。CN0 在活动和唤醒状态的常驻投票按原厂设置只写 Y 字段。`prevent_aoss_sleep` 调试接口按固件协议发送阻止或允许 AOSS 睡眠的请求。上游电池供电的 RTC 测试中，CN0 唤醒投票已符合预期，AOSD 计数仍为零。[上游 AOSD 调查记录](https://github.com/slwyts/Project-SunUEFI/blob/b9b408d2bf08df4f916661e5a7269decd1d1dea1/docs/devel/hardware/aosd.md)

## 验证镜像的日志采集

`configurations/diagnostics.nix` 只由 GNOME 验证配置导入，集中设置无线调试、日志保存与 USB 采集；单独导入硬件模块不启用这些服务。ath12k 发送修复与 DMA 池、IOMMU 附着检查、蓝牙电源延迟探测、RPMsg 别名、PCIe 复位和 GLINK 挂起修复均由 SunUEFI 的有序内核补丁提供。内核构建只引用真正使用的补丁与配置片段，板级 DTS 改动会随内核重编，单独修改 UEFI 不影响内核。

验证内核编入 ath12k 调试接口、trace 和固件转储；默认 `debug_mask=0x1072`，不自动打开逐包 trace。udev 在内核已经生成 devcoredump 后启动归档服务，只读快照并保存到 Linux 自己的状态目录。日志策略和归档服务均不修改原厂分区。现有 ramoops 与 UEFI 共用控制台内存布局，因此此处不改变它的地址和分配方式。

`configurations/usb-debug.nix` 复用固定 BSP 来源中的 NCM/ACM 脚本及 Type-C 就绪规则，不另建 gadget。ADSP 提供 GLINK/UCSI 后才允许 USB 服务绑定控制器；无线按自身硬件依赖自动启动，不等待 USB。USB 不可用时其他硬件仍正常探测，无需连接电脑才能使用镜像。ACM 控制台依赖工作队列和 USB 中断，不能保证全局硬锁死后的输出。采集命令见[安装说明](install.md#通过-usb-采集故障)。

## 检查

运行本机的脚本格式、单行复合语句检查和模块接口检查：

```sh
nix flake check
```

Python 规则统一放在 `ruff.toml`。`--no-build` 只评估检查项，不会执行 Ruff；跨架构评估和完整构建仍可分别运行：

```sh
nix flake check --all-systems --no-build
nix eval .#nixosConfigurations.piano-gnome.config.system.build.toplevel.drvPath
nix eval .#nixosConfigurations.piano-gnome.config.system.build.pianoImage.drvPath
nix build .#kernel
nix build .#gnome-image
```

完整镜像构建需要原生或远端 `aarch64-linux` builder。x86_64 主机上的评估通过，不能替代 ARM64 编译或实机启动。首次上机应确认显示、触摸、键盘、无线、蓝牙、音频、充电及挂起恢复，并保存实际镜像 SHA256 和日志。

升级 nixpkgs 时更新 `flake.lock`，升级其他来源时修改对应软件包的 fetch 定义。随后核对内核版本、补丁摘要、设备树处理、固件协议版本和 BSP 源码转换。所有配置都从同一包集取得内核和模块，不能混用旧 ESP 的内核与新 root 中的模块。
