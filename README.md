<p align="center">
  <img src="docs/assets/icon.png" width="96" height="96" alt="">
</p>

<h1 align="center">屏栖 · ScreenNest</h1>

<p align="center">
  <strong>简体中文</strong> · <a href="README.en.md">English</a>
</p>

<p align="center">在 Mac 菜单栏单独断开和恢复外接显示器，不用反复拔插线缆。</p>

<p align="center">
  <a href="build.sh"><img src="docs/assets/macos.svg" alt="最低系统版本 macOS 13"></a>
  <a href="scripts/check-bundle.sh"><img src="docs/assets/architectures.svg" alt="构建架构 arm64 和 x86_64"></a>
  <a href="LICENSE"><img src="docs/assets/license.svg" alt="许可证 GPL-3.0-only"></a>
</p>

<p align="center">
  <a href="https://seaworld008.github.io/ScreenNest/">官网与互动演示</a> ·
  <a href="ROADMAP.md">更新计划</a> ·
  <a href="https://github.com/seaworld008/ScreenNest/releases/latest"><strong>下载最新版</strong></a> ·
  <a href="#从源码构建">从源码构建</a> ·
  <a href="https://github.com/seaworld008/ScreenNest/issues">反馈问题</a>
</p>

只想用一块屏幕时，关掉暂时不用的外屏。macOS 会把它移出扩展桌面，窗口可以回到仍在使用的屏幕上。需要时再打开同一个开关。显示器是否进入待机取决于其固件。

<p align="center">
  <a href="docs/assets/readme/displays-zh-Hans.jpg"><img src="docs/assets/readme/displays-zh-Hans.jpg" width="360" alt="浅色菜单，桌面显示器已开启，第二台竖屏显示器已断开，可单独恢复"></a>
  <a href="docs/assets/readme/brightness-zh-Hans.jpg"><img src="docs/assets/readme/brightness-zh-Hans.jpg" width="360" alt="深色菜单，拖动外屏亮度至 72%，滑块上方实时显示百分比，松开以应用"></a>
</p>
<p align="center"><sub>多屏独立开关与亮度预览。截图使用示例设备名称和亮度值，点击可查看大图。</sub></p>

## 下载与安装

> [!IMPORTANT]
> 当前发布的应用采用临时签名（Ad hoc），未经 Apple 公证。应用和 DMG 均未通过本地 Gatekeeper 分发评估，macOS 可能阻止打开下载的副本。请保留系统安全保护。如需自行构建，请参阅[源码构建步骤](#从源码构建)。

1. 在 [Releases](https://github.com/seaworld008/ScreenNest/releases/latest) 选择 **DMG** 或 **应用 ZIP**，两者包含同一款通用应用。文件名含 `source` 的 ZIP 是源码包。
2. 打开磁盘映像或解压应用 ZIP，将 `屏栖 · ScreenNest.app` 拖到「应用程序」。首次使用前，退出其他正在控制同一显示器的工具，并保留一块可用屏幕。
3. 启动后点击菜单栏的显示器图标。需要开机登录后自动运行时，勾选 **设置 → 登录时启动**。

支持 macOS 13 及以上版本，界面提供简体中文、英语和土耳其语。应用使用 Swift 和 AppKit 开发，无需安装第三方运行时。

## 开关与恢复外屏

| 想做什么 | 怎么操作 |
| --- | --- |
| 只关闭某台外屏 | 关闭它右侧的开关，等待状态确认。内屏不提供关闭开关，应用也会检查是否还有其他可用屏幕。 |
| 区分同型号显示器 | 有多台外屏时，点击 **识别显示器**，对照活动屏幕上短暂显示的编号。 |
| 恢复一台或多台外屏 | 打开对应开关，或选择 **恢复全部外接显示器**，让应用逐台恢复。 |

**关屏后找不到菜单栏图标？** 菜单栏空间不足时，查看剩余桌面右上角的 **ScreenNest ▾** 浮动按钮。它会打开同一份菜单。若两个入口都不可见，在访达中再次打开正在运行的应用，确认 **恢复全部外接显示器**。仍无画面时，保留可用屏幕并检查或重新连接线缆。

断开状态和确认后的显示模式只在当前登录会话内生效。退出应用不会自动撤销这些更改。若希望恢复原来的桌面布局，请先重新开启外屏并选回原模式。

## 亮度与记忆

- **拖动预览，松手应用。** 拖动时，滑块上方和右侧同步显示百分比。按住暂停或往回拖都不会提前写入亮度。松手后应用最终值，成功读回后按屏幕分别记忆。
- **保存其他方式调出的亮度。** 用键盘或显示器按键调好后，选择 **亮度设置 → 记住当前亮度**。选择 **忘记已保存的亮度** 可停止自动恢复该屏幕的亮度。
- **自动恢复。** 应用启动、电脑唤醒或显示器重新连接时会恢复已记住的亮度。切换显示模式时，只有硬件读数仍符合记忆值，才会复核该外屏。新的手动调节优先，macOS 自动亮度仍可随环境光变化。

<details>
<summary>亮度滑块不可用，或同型号显示器记错了亮度？</summary>

外屏需要支持系统原生亮度控制，或支持 DDC/CI 且连接链路能传递命令。检查显示器菜单中的 DDC/CI 选项、线缆和转接器。部分扩展坞会阻断控制命令。应用无法可靠匹配控制通道时，硬件亮度可能不可用。

序列号缺失或重复时，亮度记录可能跟随接口。换线后请先核对屏幕编号。

**保存到显示器硬件** 默认关闭。启用后，手动调节或明确保存亮度时，应用可请求显示器保存当前设置。部分显示器还会保存其他参数。断电后能否保留取决于固件。

</details>

## 分辨率与刷新率

在已开启的外屏下选择 **分辨率** 或 **刷新率**。应用只列出 macOS 提供的桌面模式，包括可用的 HiDPI 选项。切换分辨率时优先沿用当前刷新率，若需要更改，菜单会标明新的刷新率。

<p align="center">
  <a href="docs/assets/readme/refresh-zh-Hans.jpg"><img src="docs/assets/readme/refresh-zh-Hans.jpg" width="440" alt="刷新率子菜单，当前为 2560 × 1440、144 Hz，另有 120 Hz 和 60 Hz 可选"></a>
</p>

切换后请在 **15 秒内**选择 **保留**。若画面异常，可立即还原，或等待倒计时结束，应用会尝试恢复原模式。可选组合取决于 Mac、显示器和连接方式。屏栖不会创建自定义分辨率或虚拟显示器。

## 从源码构建

需要较新的 Swift 编译器和 macOS SDK，可通过 Xcode 或 Xcode Command Line Tools 获取。

```sh
git clone https://github.com/seaworld008/ScreenNest.git
cd ScreenNest
./test.sh
./build.sh
./scripts/check-bundle.sh
open "build/屏栖 · ScreenNest.app"
```

默认构建生成临时签名的通用应用，不会覆盖已安装的副本。运行前请退出其他正在运行的 ScreenNest 实例。

<details>
<summary>测试、打包与兼容性说明</summary>

| 命令 | 检查内容 |
| --- | --- |
| `./test.sh` | 使用模拟设备和内存偏好验证屏幕识别、亮度记忆、滑块交互及模式回滚。 |
| `./scripts/check-bundle.sh` | 检查应用标识、架构、最低系统版本、本地化、图标、许可证和签名，不启动应用。 |
| `./test.sh --probe` | 可选的只读实机探测，读取连接状态、硬件亮度和支持的显示模式。菜单写入测试使用模拟设备。 |
| `./scripts/package-local.sh` | 从本地临时签名构建生成 ZIP、DMG 和对应源码包，并从源码重新构建核对。需要 Python 3.9 或更高版本。 |

部分功能依赖 macOS 私有接口，系统更新可能影响兼容性。通用构建包含 Apple Silicon 和 Intel 两种架构，硬件行为仍需在目标设备上验证。参阅[发布说明与验证流程](RELEASING.md)。

</details>

## 许可与致谢

屏栖基于 Sezer Iltekin 的 [Unplug](https://github.com/iltekin/unplug) 开发，详见 [NOTICE](NOTICE)。

ScreenNest © 2026 seaworld008，按 [GNU 通用公共许可证第 3 版](LICENSE)（仅限 `GPL-3.0-only`）分发，不提供担保。
