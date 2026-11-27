# Notch Terminal

把鼠标移到屏幕顶部中央的刘海，停留约 0.3 秒即可展开终端并输入命令。鼠标移出约 0.1 秒后自动收起，再展开会继续原来的 shell 会话和滚动记录。点击刘海或菜单栏的终端图标也可以打开。终端有焦点时可用 `⌘W` 收起，右上角的箭头用于重启 shell。

悬停默认打开终端。保持指针在面板内，双指左滑向文件架移动一页，右滑向正在播放移动一页。从文件架右滑、从正在播放左滑都会回到终端。也可以点击顶部任意标签切换，高亮会随页面移动。

应用在菜单栏常驻，可通过菜单退出。它使用当前账户的登录 shell，从用户主目录启动。输入 `exit` 会结束当前会话，右上角的按钮可开启新会话。在带刘海的显示器可用时，面板收起后完全透明，悬停触发区贴合物理刘海。只有无刘海的显示器时，触发区位于顶部中央。

展开面板的四角采用相同的圆弧。面板默认宽度为 560 点，高度随显示器可用高度调整。

## 临时文件架

1. 从 Finder 或桌面把文件拖到刘海，停在刘海上松手即可暂存。一次可以放多个文件。
2. 切到微信、QQ、WhatsApp 或其他支持拖入附件的窗口，再把鼠标移到刘海并双指左滑打开文件架。
3. 把文件名拖到聊天窗口。要带走整批文件，拖动「拖出全部」。

也可以从面板顶部标签或菜单栏打开文件架。暂存内容会在 App 运行期间保留，移除和清空只清理文件架条目，原文件仍留在原位。

## 正在播放

从终端右滑、点击「正在播放」标签或从菜单栏打开媒体面板。QQ 音乐、Apple Music、浏览器等 App 在提供 macOS「正在播放」会话时，面板会显示播放器以及它提供的标题、封面和进度。播放、暂停和切歌按钮取决于当前播放器支持的操作。

在 macOS 15 或更新版本上，只有音频输出的应用可以显示名称。媒体读取在打开「正在播放」时启动，收起或切换标签时停止。Apple 系统更新可能影响媒体会话读取组件。

## 构建

目标是 Apple Silicon 和 macOS 14.0 或更新版本。使用带 macOS 15 SDK 或更新版 SDK 的 Command Line Tools 或 Xcode，在本项目目录运行以下命令。SwiftTerm 和媒体组件的源码已随项目提供，构建过程可离线完成。

```sh
./build.sh
open 'dist/Notch Terminal.app'
```

`dist/Notch Terminal.app` 是本机临时签名的 arm64 应用包。构建前可用 `xcode-select --install` 安装 Command Line Tools。运行时可从 Finder 双击应用，也可将其拖到“应用程序”。如果 Atoll 正在使用同一个刘海，退出 Atoll 后再试这个应用。

## 上游与依赖

- 基线来自官方发布仓库 `Ebullioscopic/Atoll` 的稳定版 `v2.3.3`，提交为 `e21cdf7b10e62e82ddbc9c23158e6e8cf5b21cf5`。原项目的终端位于标准模式的一个标签页。 [Atoll 发布页](https://github.com/Ebullioscopic/Atoll/releases/tag/v2.3.3)
- 原版终端用 SwiftTerm 的 `LocalProcessTerminalView` 启动真实的 PTY 会话。终端外观用 SwiftUI 和 AppKit，终端与悬停设置由 `Defaults` 提供，切换终端标签的快捷键由 `KeyboardShortcuts` 提供。 [终端源码](https://github.com/Ebullioscopic/Atoll/blob/v2.3.3/DynamicIsland/components/Notch/NotchTerminalView.swift) · [终端会话管理](https://github.com/Ebullioscopic/Atoll/blob/v2.3.3/DynamicIsland/managers/TerminalManager.swift) · [上游依赖锁文件](https://github.com/Ebullioscopic/Atoll/blob/v2.3.3/DynamicIsland.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved)
- 本应用在 Atoll 的刘海轮廓上调整了顶部圆角，沿用悬停预览、默认弹簧参数和终端外框。窗口和输入焦点使用 AppKit，视图使用 SwiftUI，终端使用上游锁定的 SwiftTerm `1.13.0`，提交为 `8e7a1e154f470e19c709a00a8768df348ba5fc43`。 [刘海交互源码](https://github.com/Ebullioscopic/Atoll/blob/v2.3.3/DynamicIsland/ContentView.swift) · [SwiftTerm 源码](https://github.com/migueldeicaza/SwiftTerm/tree/8e7a1e154f470e19c709a00a8768df348ba5fc43)
- 媒体面板从源码构建 Atoll 同款 MediaRemote Adapter，使用 `v0.9.0`，提交为 `2ef957c736256cee7905c9f3f1c7e279087bf195`。该组件通过系统 Perl 和 MediaRemote 读取及控制当前媒体会话。音频输出来源使用 CoreAudio 进程列表。 [MediaRemote Adapter 发布页](https://github.com/ungive/mediaremote-adapter/releases/tag/v0.9.0)

## 许可证与署名

Atoll 派生部分按 GPL v3 或更高版本提供，SwiftTerm 保留 MIT 许可证，MediaRemote Adapter 保留 BSD 3-Clause 许可证。许可证、作者署名及修改记录随源码与应用包提供。转发应用包时请同时提供完整的对应源码和构建脚本。 [Atoll LICENSE](https://github.com/Ebullioscopic/Atoll/blob/v2.3.3/LICENSE) · [SwiftTerm LICENSE](https://github.com/migueldeicaza/SwiftTerm/blob/8e7a1e154f470e19c709a00a8768df348ba5fc43/LICENSE) · [MediaRemote Adapter LICENSE](https://github.com/ungive/mediaremote-adapter/blob/v0.9.0/LICENSE)

## 本机验证

在 M5 MacBook Air（macOS 27.3）上使用 Command Line Tools 构建和临时签名，验证了 `.app` 的启动、菜单栏常驻和退出。实机集成测试确认了物理刘海定位、悬停展开、移出收起、终端键盘焦点、真实 shell 命令、会话和滚动记录保留，以及重启后旧进程被回收。

媒体面板读取了本机 QQ 音乐的会话与可用操作。使用模拟媒体会话验证了控制指令、错误提示和重复打开面板。程序模拟的鼠标与滚动事件验证了左右切换及暂存文件和 shell 会话保留。

实际触控板手势、在 QQ 音乐、Apple Music 及各浏览器中执行播放控制、全屏空间、多显示器及其他 macOS 版本仍待验证。
