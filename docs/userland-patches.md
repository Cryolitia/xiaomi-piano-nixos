# Piano 用户态补丁清单

按 [nixpkgs f4a03c00](https://github.com/NixOS/nixpkgs/tree/f4a03c008967841f2a0b3cb7c436fc6fc31671f6) 和 [Project-SunUEFI 73f5ed6a](https://github.com/slwyts/Project-SunUEFI/tree/73f5ed6adaacf1775a7995397ecae9c805847e1c) 核对。统计本项目在 nixpkgs 包上额外应用的源码补丁，包括按条件应用的补丁，不计 nixpkgs 自带补丁、配置和打包脚本。

- 共 **13 个用户态包、39 个补丁**。其中 38 个来自包的 `patches` 列表，另 1 个是 Mesa 构建时检测到缺失 A830v1 ID 后应用的补丁。
- `piano-gnome` 的构建依赖中有 **12 个包、38 个补丁**。Freon 只在选用该扩展时生效。下游可以自行替换服务包，也可以选择其他桌面。
- 表中链接指向具体补丁。libssc 的前三项指向生成对应补丁的两个上游文件。另列[项目单独打包的组件](#项目单独打包的组件)和[树外模块](#树外模块)，两者均不计入上述总数。

## 图形、蓝牙、笔和指纹

[Mesa](../packages/mesa/default.nix) 由 `hardware.graphics.package` 选择。[BlueZ](../packages/bluez/default.nix) 由蓝牙服务选择，当前从 nixpkgs 的 5.87 升至 5.88，保留 readline 链接适配，移除已上游修复的 UUID 补丁和已删除的 gatttool 安装步骤。[libwacom](../modules/piano/runtime.nix) 和 [libfprint](../packages/fingerprint/libfprint.nix) 使用 overlay。

| 包 | 补丁 | 用途 |
|---|---|---|
| Mesa 26.2.6 | [display-enumeration-render-only][mesa-1] | Vulkan 枚举仅支持渲染的 DRM 节点时，遇到 `EOPNOTSUPP` 返回空显示列表，避免误报内存不足。 |
| Mesa | [freedreno-gmem-framebuffer-fetch][mesa-2] | 在 A7xx 及更新 GPU 上同步 GMEM 加载和快速清屏，防止 framebuffer fetch 读到旧像素。 |
| Mesa | [A830v1 芯片 ID](https://github.com/blu-sharky/piano-mesa/blob/a89c1e46eef3e161520b084479928aaa5a8e8732/patches/0001-freedreno-Add-chip-id-support-for-A830v1.patch) | 给 Freedreno 增加 `0xffff44050001`。当前源码只有相近的 A830 和 KGSL ID，后续版本若已有该 ID 会跳过。 |
| BlueZ 5.88 | [0001-hog-read-uncached-pnp-id][bluez-1] | 首次建立低功耗蓝牙 HID 设备前读取未缓存的 PnP ID，避免厂商和产品 ID 都变成零。 |
| BlueZ | [0002-mpris-proxy-handle-signals-in-main-loop][bluez-2] | 在 GLib 主循环处理 mpris-proxy 退出信号，避免退出时死锁或丢失信号。 |
| libwacom 2.20.0 | [0001-spi-digitizers-and-xiaomi-pad][libwacom-1] | 识别 SPI 数位板和小米手写笔，向桌面报告压力和倾斜能力，避免误报倒置橡皮擦。 |
| libfprint 1.94.100 | [0001-piano-goodix-uio][libfprint-1] | 通过具名 UIO 节点发现 Goodix 传感器，把录入、验证、删除和取消接入 fprintd。 |
| libfprint | [0002-build-goodix-backend-from-source][libfprint-2] | 随目标 libfprint 编译 Goodix 后端，避免跨发行版预编译库的 ABI 问题。 |

## 传感器

[传感器配方](../packages/sensors/default.nix) 为 SensorProxy 和诊断工具提供同一份 libssc。启用 `hardware.sensor.iio` 时使用这套组件。系统其余包仍可使用 nixpkgs 原版 libssc。

| 包 | 补丁 | 用途 |
|---|---|---|
| libssc 0.4.4 | [0001-fix-sensor-property-types][libssc-1] | 让流类型、可用性和采样率的 GObject 属性类型与读取函数一致，避免类型断言。 |
| libssc | [0002-raw-vector-reports][libssc-2] | 保留原始传感器事件并校验向量数据边界，供诊断程序读取。 |
| libssc | [0003-piano-ssc-vector-cli][libssc-3] | 构建 `piano-ssc-vector`，可直接检查 SSC 向量报告。 |
| libssc | [0005-bound-sensor-open][libssc-4] | 等待首个报告时支持超时和取消，避免无限等待或重复完成同一个请求。 |
| iio-sensor-proxy 3.9 | [ssc-claim-race][iio-sensor-proxy-1] | 驱动打开期间若桌面已经申请传感器，初始化结束后补启动采样，避免旋转方向一直未知、光照一直为零。 |
| iio-sensor-proxy | [ssc-report-polling-failure][iio-sensor-proxy-2] | 将 SSC 启动失败返回给等待中的 D-Bus 客户端，允许重新申请。 |

## GNOME 和登录

[GNOME 模块](../modules/piano/gnome.nix) 仅在启用 GNOME 时覆盖相应桌面包。GDM 补丁还要求启用 GDM。

| 包 | 补丁 | 用途 |
|---|---|---|
| GDM 51.0 | [0001-local-display-wait-for-kms-connectors][gdm-1] | 等有显示连接器的原生 KMS 设备就绪后再启动登录界面，避免固件帧缓冲或纯渲染节点触发过早启动。 |
| GDM | [0003-session-worker-close-cancelled-reauthentication][gdm-2] | 清理取消或被替换的解锁认证会话，避免残留 PAM 进程和 D-Bus 连接。 |
| Mutter 51.0 | [0001-kms-empty-gamma-bypass][mutter-1] | 将空 Gamma LUT 作为 KMS 旁路请求，避免对空表重采样。 |
| Mutter | [0003-wayland-touch-ignore-cancelled-grab][mutter-2] | 忽略已取消触摸序列发起的移动或缩放操作，避免访问已清除的 Wayland 焦点。 |
| GNOME Settings Daemon 51.0 | [0001-power-optional-device-ambient-profile-51][gnome-settings-daemon-1] | 在 Piano 上按环境光曲线、阈值和延时调节亮度，熄屏时暂停，保留 SensorProxy 原始读数。 |
| GNOME Settings Daemon | [0001-power-refresh-keyboard-backlight-after-hotplug][gnome-settings-daemon-2] | 键盘热插拔或 UPower 重启后重新读取背光范围和亮度，保留关闭状态。 |
| GNOME Settings Daemon | [0002-power-restore-screensaver-state-on-startup][gnome-settings-daemon-3] | 启动时查询屏保状态，避免锁屏期间服务重启造成黑屏但背光常亮。 |
| GNOME 控制中心 51.0 | [0001-about-gunyah-primary-domain][gnome-control-center-1] | 只在确认 Gunyah 主域 VMID 3 且类型为 `vm-other` 时隐藏“关于”中的虚拟化行，底层识别保持原样。 |
| GNOME 控制中心 | [0001-users-wait-for-verification-before-enrolling][gnome-control-center-2] | 等待 fprintd 停止验证，再开始录入新指纹，避免设备忙。 |
| GNOME Shell 51.0 | [0001-shell-dbus-lock-reply-when-shown][gnome-shell-1] | 锁屏已显示时立即答复 D-Bus Lock 请求，避免先锁屏再合盖时等待超时。51.2 已包含此修复。 |
| GNOME Shell | [0002-screenshield-lock-before-sleep][gnome-shell-2] | 挂起打断锁屏动画时立即完成锁屏，及时释放挂起抑制锁。 |
| Freon 62 | [freon-pause-display-polling][freon-1] | 无活动显示输出时暂停传感器定时查询和界面刷新，亮屏后立即重读。保留虚拟输出场景。 |

## PipeWire 1.6.11

[相机模块](../modules/piano/camera.nix) 在启用 PipeWire 时指定[带补丁的服务包](../packages/pipewire/default.nix)，同时让 WirePlumber 使用相同的 SPA 插件。以下 13 个补丁修改 PipeWire 内的 GStreamer、V4L2、libcamera 适配层或公共节点逻辑。GStreamer 和 libcamera 本身未打补丁。

| 补丁 | 用途 |
|---|---|
| [0001-gst-fraction-range][pipewire-1] | 限制 SPA 分数到 GStreamer 可表示的范围，防止溢出后丢失帧率字段。 |
| [0002-gst-preferred-caps][pipewire-2] | 转换成 GStreamer caps 时保留设备偏好的尺寸和帧率等参数。 |
| [0003-gst-format-tests][pipewire-3] | 保持宽高成对，正确处理范围、步长和枚举匹配，避免拼出相机不支持的分辨率，并补测试。 |
| [0004-gst-retain-running-caps][pipewire-4] | 当前格式仍符合协商结果时继续采集，避免反复重启视频流。 |
| [0005-gst-pool-lock-order][pipewire-5] | 统一缓冲区回收时的加锁顺序，避免关闭相机时死锁。 |
| [0006-gst-copy-memptr][pipewire-6] | 在归还缓冲区前复制借用的 MemPtr 数据，避免格式切换后下游仍访问失效映射。 |
| [0007-v4l2-copy-buffer-pool][pipewire-7] | 把复制帧的缓冲池和内核采集索引分开，及时归还内核缓冲区，避免下游持帧时覆盖数据或时钟停滞。 |
| [0013-gst-report-incompatible-capture-format][pipewire-8] | 当前格式与新客户端能力无交集时明确报错，避免客户端一直等待协商。 |
| [0009-client-node-empty-params][pipewire-9] | 允许可读参数的枚举结果为空，使没有可用控制项的相机节点仍可激活。 |
| [0011-libcamera-0.8-camera-location][pipewire-10] | 兼容 libcamera 0.8 获取相机位置的新接口。 |
| [0012-libcamera-apply-negotiated-framerate][pipewire-11] | 用帧时长限制校验并应用协商帧率。 |
| [0014-libcamera-report-validated-format][pipewire-12] | 按 libcamera 实际校验的像素格式和尺寸上报结果，拒绝无法满足的精确请求。 |
| [0015-libcamera-enumerate-formats-by-index][pipewire-13] | 按指定索引枚举格式，让分页或交错查询得到一致的分辨率列表。 |

## 项目单独打包的组件

[qcom-va-driver](../packages/qcom-va-driver/default.nix) 通过 VA-API 使用 Qualcomm Iris 编解码器。当前包含 6 个上游补丁和 1 个本地策略补丁。

| 补丁 | 用途 |
|---|---|
| [df0e5868](../packages/qcom-va-driver/upstream-patches/df0e5868a7fec9df368c4f6564b8b0f53a1f8e74.patch) | 允许导入色度平面不在整行边界上的 NV12/P010 DMA-BUF。 |
| [3678973b](../packages/qcom-va-driver/upstream-patches/3678973b687be0fcbcdd1f0ccf9594eae2a85af6.patch) | 在 Vulkan 后处理中使用实际色度偏移。 |
| [f5f179d9](../packages/qcom-va-driver/upstream-patches/f5f179d9c770390e1afc7aca3d5808a996a7bc4f.patch) | 只调整换行。 |
| [ffc9c6d1](../packages/qcom-va-driver/upstream-patches/ffc9c6d19e5deeb9211c41919cc60eb515d27ecc.patch) | 将未对齐的导入交给 CPU 复制。 |
| [f31c431b](../packages/qcom-va-driver/upstream-patches/f31c431bff6fcfc3ee0be172f0ce52e4b0c86f7e.patch) | 修复对应日志参数。 |
| [0ae06b5a](../packages/qcom-va-driver/upstream-patches/0ae06b5aba950694c04f00f7ef79cab4b50599cd.patch) | 将 P010 行跨度对齐到 256 字节。 |
| [本地策略](../packages/qcom-va-driver/prefer-cpu-small-linear-decode-copies.patch) | 对小型、线性、缓存一致的解码导出优先用 CPU 复制。 |

- [piano-sensors](../packages/sensors/default.nix) 的 [3 个外层补丁](https://github.com/slwyts/Project-SunUEFI/tree/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/piano-sensors) 从只读映射导入本机 vendor 和 ODM 的传感器配置，并提供上表的 libssc 属性、原始向量和命令行工具补丁。后两项是补丁的封装，避免重复统计。
- [相机 Quad CFA](../packages/camera/quad.nix) 对 Rust 依赖 demosaic 0.3.0 应用 [1 个补丁](https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/demosaic/0.3.0/0001-fix-quad-patterns.patch)，修正 Quad Bayer 不同排列的颜色和像素位置判断。

## 树外模块

[v4l2loopback 0.15.4](../packages/camera/default.nix) 是独立于 Linux 源码树的内核模块。[4 个补丁](https://github.com/slwyts/Project-SunUEFI/tree/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/v4l2loopback/0.15.4) 依次实现采集端与生产端的格式协商、原始时间戳和 mmap 缓冲区交接、裁剪查询和默认尺寸、离散分辨率枚举。它们与 `piano-camerad` 配套。

## 打包差异与排除项

- `alsa-ucm-conf` 叠加板级 UCM 配置，WirePlumber 使用项目指定的 PipeWire 包。见[音频模块](../modules/piano/audio.nix)和[相机模块](../modules/piano/camera.nix)。
- [指纹后端](../packages/fingerprint/default.nix) 在构建时插入 Nix store 固件查找路径，供 libfprint 与诊断程序共享。[传感器导入器](../packages/sensors/default.nix) 和 [BSP 脚本](../packages/bsp/transform.py) 也有解释器、工具与运行目录替换。
- [补丁选择器](../packages/sunuefi-patches.nix) 检查版本和哈希并过滤目标平台。当前未引入 GDM 的 Xsession 改动、PipeWire 的 Debian 专用 V4L2 过渡补丁，也没有引入 SunUEFI 的 FFmpeg、GTK、KWin 等其他发行版补丁。

[mesa-1]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/mesa/display-enumeration-render-only.patch
[mesa-2]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/mesa/freedreno-gmem-framebuffer-fetch.patch
[bluez-1]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/bluez/5.88/0001-hog-read-uncached-pnp-id.patch
[bluez-2]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/bluez/5.88/0002-mpris-proxy-handle-signals-in-main-loop.patch
[libwacom-1]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/libwacom/2.20/0001-spi-digitizers-and-xiaomi-pad.patch
[libfprint-1]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/libfprint/1.94.100/0001-piano-goodix-uio.patch
[libfprint-2]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/libfprint/1.94.100/0002-build-goodix-backend-from-source.patch
[libssc-1]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/piano-sensors/0002-fix-libssc-property-types.patch
[libssc-2]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/piano-sensors/0003-libssc-raw-vector-reports.patch
[libssc-3]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/piano-sensors/0003-libssc-raw-vector-reports.patch
[libssc-4]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/piano-sensors/5/libssc/0005-bound-sensor-open.patch
[iio-sensor-proxy-1]: https://github.com/blu-sharky/piano-sensors/blob/65a92202db65ad13493b43fbf15d6abb3b7bcf92/patches/iio-sensor-proxy/ssc-claim-race.patch
[iio-sensor-proxy-2]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/piano-sensors/5/iio-sensor-proxy/ssc-report-polling-failure.patch
[gdm-1]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/gdm/51.0/0001-local-display-wait-for-kms-connectors.patch
[gdm-2]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/gdm/51.0/0003-session-worker-close-cancelled-reauthentication.patch
[mutter-1]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/linux/desktops/gnome/patches/mutter/0001-kms-empty-gamma-bypass.patch
[mutter-2]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/linux/desktops/gnome/patches/mutter/0003-wayland-touch-ignore-cancelled-grab.patch
[gnome-settings-daemon-1]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/gnome-settings-daemon/0001-power-optional-device-ambient-profile-51.patch
[gnome-settings-daemon-2]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/gnome-settings-daemon/51.0/0001-power-refresh-keyboard-backlight-after-hotplug.patch
[gnome-settings-daemon-3]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/gnome-settings-daemon/51.0/0002-power-restore-screensaver-state-on-startup.patch
[gnome-control-center-1]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/linux/desktops/gnome/patches/control-center/0001-about-gunyah-primary-domain.patch
[gnome-control-center-2]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/gnome-control-center/51.0/0001-users-wait-for-verification-before-enrolling.patch
[gnome-shell-1]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/gnome-shell/51.0/0001-shell-dbus-lock-reply-when-shown.patch
[gnome-shell-2]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/gnome-shell/0002-screenshield-lock-before-sleep.patch
[freon-1]: ../packages/freon/freon-pause-display-polling.patch
[pipewire-1]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/pipewire/1.6.9/0001-gst-fraction-range.patch
[pipewire-2]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/pipewire/1.6.11/0002-gst-preferred-caps.patch
[pipewire-3]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/pipewire/1.6.9/0003-gst-format-tests.patch
[pipewire-4]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/pipewire/1.6.9/0004-gst-retain-running-caps.patch
[pipewire-5]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/pipewire/1.6.9/0005-gst-pool-lock-order.patch
[pipewire-6]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/pipewire/1.6.9/0006-gst-copy-memptr.patch
[pipewire-7]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/pipewire/1.6.9/0007-v4l2-copy-buffer-pool.patch
[pipewire-8]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/pipewire/1.6.9/0013-gst-report-incompatible-capture-format.patch
[pipewire-9]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/pipewire/1.6.9/0009-client-node-empty-params.patch
[pipewire-10]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/pipewire/1.6.9/0011-libcamera-0.8-camera-location.patch
[pipewire-11]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/pipewire/1.6.9/0012-libcamera-apply-negotiated-framerate.patch
[pipewire-12]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/pipewire/1.6.9/0014-libcamera-report-validated-format.patch
[pipewire-13]: https://github.com/slwyts/Project-SunUEFI/blob/73f5ed6adaacf1775a7995397ecae9c805847e1c/patches/pipewire/1.6.9/0015-libcamera-enumerate-formats-by-index.patch
