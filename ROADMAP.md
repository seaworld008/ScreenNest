# 屏栖 · ScreenNest 更新计划

简体中文 · [English](ROADMAP.en.md) · [当前功能](README.md) · [发布记录](https://github.com/seaworld008/ScreenNest/releases)

**目标**是让你接上平板后，在菜单栏看见可用设备，点一次「扩展」就能把 Mac 窗口拖过去。用完断开，其他屏幕继续工作。

目前的 1.0 系列管理 macOS 已识别的显示器，支持开关外屏、调节硬件亮度、预览分辨率和刷新率。**平板连接、虚拟显示器、排列与镜像控制均在规划中。** 下列版本是讨论顺序，没有承诺发布日期、兼容机型或实测性能。

## 先判断设备能接收什么

| 接入设备 | 计划中的接入方式 | 首次使用条件 |
| --- | --- | --- |
| 支持随航的 iPad | 优先复用 macOS 随航，有线或无线 | 两端使用同一 Apple 账户并启用双重认证。有线需要数据线和 iPad 信任这台 Mac，无线还需符合 Apple 的连续互通条件。 |
| USB-C 显示器、便携屏、支持 DP-in 的平板 | 作为物理显示器，由 macOS 识别 | 显示器端口必须能接收视频，线缆必须能传输视频。具备 DP-out 的平板未必有输入能力。 |
| 无视频输入的 Android 平板 | Mac 创建独立桌面，平板运行接收端 | 需要用户配对和授权。先做局域网，再按设备能力评估 USB。 |

## 拟定里程碑

### v1.1 · 随航与扩展模式

- 在菜单中区分「已接入」「可连接」「连接中」「已扩展」「已镜像」和「需要处理」。USB 枚举只触发刷新，随航可用性以系统为准。同一台设备的有线、无线入口应合并。
- 先验证用户在系统里完成首次连接后，屏栖能否可靠地再次连接、断开。优先有线，保留无线选择。若无法确认传输方式，显示实际已知状态。
- 只在已验证的系统上尝试直接连接。尚未找到公开、稳定的随航启动接口。将私有接口隔离，失效时提供「打开显示器设置」和明确指引，不代替用户确认信任。
- 为可支持的外屏提供「扩展」「镜像」切换，明确镜像来源。以系统回报的桌面关系确认结果，保留撤销入口。拒绝、超时或中途拔线时重新枚举，避免假成功。
- **验收**需要实机验证内屏、物理外屏与 iPad 共存，窗口能独立拖放，切换镜像后可恢复。覆盖平板锁屏、未信任、重复点击、断线与系统接口不可用。

### v1.2 · 布局记忆与重连

- 先支持上、下、左、右的相对位置，再评估精细排列。按可靠设备标识和当前组合恢复，遇到同名、身份不明或缺失屏幕时让用户确认。
- 自动扩展默认关闭。仅对用户主动启用的设备尝试，限制失败重试次数，尊重手动断开。线缆拔出后先确认会话是否仍在无线运行。
- **验收**覆盖插拔、重启、睡眠唤醒、换接口、两台同型号外屏、拔掉扩展坞和菜单栏空间不足。保存操作前快照，失败时恢复可用布局，不覆盖更新的手动选择。

### v1.3 · Android 局域网原型

- 先验证能否可靠创建、识别和回收独立虚拟显示器。ScreenCaptureKit 负责采集，创建虚拟屏需要单独验证系统接口和版本兼容性。
- 在获得屏幕录制授权后只采集选中的虚拟屏，评估用 VideoToolbox 编码、Android MediaCodec 解码。先做只读画面，配对和传输只在本地进行，验证对端身份并加密传输。
- **验收**需要能将不同窗口放在 Mac 和平板上。拒绝授权、接收端退出、网络中断时停止采集并清理会话，绝不回退到发送主屏。记录延迟、帧率、能耗和重连耗时。

### v1.4 · Android 有线连接与可选输入

- 评估 Android Open Accessory 等 USB 数据通道，按机型验证配件模式、授权和重新插拔。目标是无需调试模式或第三方驱动。不支持时明确提示原因，保留局域网入口。
- 单独评估触控、笔和鼠标回传。远程输入默认关闭，需独立授权、可随时撤销，并限制在配对会话内。
- **验收**覆盖仅充电线、权限拒绝、不同厂商、无网络、旋转、缩放、断线与重连，验证输入映射与断开后的权限边界。

## 所有阶段的发布条件

1. 保留至少一块可用屏幕，不为内屏增加关闭开关。平板连接失败时保留物理显示器和原有恢复入口。
2. 将随航、物理输出和虚拟会话分别管理。只有能可靠匹配的硬件才开放亮度控制，避免向错误设备发出 DDC/CI 指令。
3. 分开记录模拟测试、系统状态、实际画面和硬件回读。记录机型、系统、线缆、连接方式及未测组合，测试后恢复原状态。未经实机验证的能力不列入已支持清单。

## 调研依据

- [Apple 随航的设备要求与设置](https://support.apple.com/zh-cn/102597) · [扩展与镜像 Mac 桌面](https://support.apple.com/zh-cn/guide/mac-help/mchlb5f905a1/mac)
- [BetterDisplay 的首次连接流程](https://betterdisplay.pro/guide/technical-reference/sidecar/) · [sidecarctl 的私有接口实验](https://github.com/tsilenzio/sidecarctl)
- [联想 Tab Extreme 的 DP-in 与 DP-out](https://support.lenovo.com/us/en/solutions/ht515162-lenovo-tab-extreme-frequently-asked-questions-faqs) · [Duet 的有线连接示例](https://www.duetdisplay.com/help-center/how-to-connect-your-ipad-iphone-or-android-with-a-usb-cable)
- [ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit) · [VideoToolbox](https://developer.apple.com/documentation/videotoolbox) · [MediaCodec](https://developer.android.com/reference/android/media/MediaCodec) · [Android USB 配件模式](https://source.android.com/docs/core/interaction/accessories/protocol)

第三方项目仅供调研。屏栖目前无需这些应用。欢迎在 [GitHub Issues](https://github.com/seaworld008/ScreenNest/issues) 分享机型和使用场景，请隐去序列号和账户信息。
