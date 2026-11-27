# Notch Terminal

基于 Atoll v2.3.3 的独立开源衍生版。 [Atoll 源码](https://github.com/Ebullioscopic/Atoll/tree/v2.3.3)

把鼠标移到屏幕顶部中央的刘海，停留约 0.3 秒即可展开终端并输入命令。鼠标移出约 0.1 秒后自动收起，再展开会继续原来的 shell 会话和滚动记录。点击刘海或菜单栏的终端图标也可以打开。终端有焦点时可用 `⌘W` 收起，右上角的箭头用于重启 shell。

应用在菜单栏常驻，可通过菜单退出。它使用当前账户的登录 shell，从用户主目录启动。输入 `exit` 会结束当前会话，右上角的按钮可开启新会话。在带刘海的显示器可用时，面板收起后完全透明，悬停触发区贴合物理刘海。只有无刘海的显示器时，触发区位于顶部中央。

展开面板的左上角和右上角向内收成椭圆弧，顶边比面板主体窄。面板默认宽度为 560 点，高度随显示器可用高度调整。

## 临时文件架

1. 从 Finder 或桌面把文件拖到刘海，停在刘海上松手即可暂存。一次可以放多个文件。
2. 切到微信、QQ、WhatsApp 或其他支持拖入附件的窗口，再把鼠标移到刘海打开文件架。
3. 把文件名拖到聊天窗口。要带走整批文件，拖动「拖出全部」。

也可以从面板顶部标签或菜单栏打开文件架。暂存内容会在 App 运行期间保留，移除和清空只清理文件架条目，原文件仍留在原位。

## 下载

在 [GitHub Releases](https://github.com/zxa1one/Mac-terminal-with-a-notch/releases/latest) 下载 Apple Silicon 应用包。解压后双击 Notch Terminal.app。应用采用临时签名，也可从下面的步骤自行构建。 [Apple 的应用打开说明](https://support.apple.com/en-us/102445)

## 构建

目标是 Apple Silicon 和 macOS 14.0 或更新版本。构建使用 Apple 的 Swift 工具链。可在安装 Command Line Tools（建议 Swift 6 或更新）或完整 Xcode 后，在本项目目录运行以下命令。SwiftTerm 源码已随项目提供，构建过程可离线完成。

```sh
./build.sh
open 'dist/Notch Terminal.app'
```

`dist/Notch Terminal.app` 是本机临时签名的 arm64 应用包。构建前可用 `xcode-select --install` 安装 Command Line Tools。运行时可从 Finder 双击应用，也可将其拖到“应用程序”。如果 Atoll 正在使用同一个刘海，退出 Atoll 后再试这个应用。

## 上游与依赖

- 基线来自官方发布仓库 `Ebullioscopic/Atoll` 的稳定版 `v2.3.3`，提交为 `e21cdf7b10e62e82ddbc9c23158e6e8cf5b21cf5`。原项目的终端位于标准模式的一个标签页。 [Atoll 发布页](https://github.com/Ebullioscopic/Atoll/releases/tag/v2.3.3)
- 原版终端用 SwiftTerm 的 `LocalProcessTerminalView` 启动真实的 PTY 会话。终端外观用 SwiftUI 和 AppKit，终端与悬停设置由 `Defaults` 提供，切换终端标签的快捷键由 `KeyboardShortcuts` 提供。 [终端源码](https://github.com/Ebullioscopic/Atoll/blob/v2.3.3/DynamicIsland/components/Notch/NotchTerminalView.swift) · [终端会话管理](https://github.com/Ebullioscopic/Atoll/blob/v2.3.3/DynamicIsland/managers/TerminalManager.swift) · [上游依赖锁文件](https://github.com/Ebullioscopic/Atoll/blob/v2.3.3/DynamicIsland.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved)
- 本应用在 Atoll 的刘海轮廓上调整了顶部圆角，沿用悬停预览、默认弹簧参数和终端外框。窗口和输入焦点使用 AppKit，视图使用 SwiftUI，外部库只有上游锁定的 SwiftTerm `1.13.0`，提交为 `8e7a1e154f470e19c709a00a8768df348ba5fc43`。 [刘海交互源码](https://github.com/Ebullioscopic/Atoll/blob/v2.3.3/DynamicIsland/ContentView.swift) · [SwiftTerm 源码](https://github.com/migueldeicaza/SwiftTerm/tree/8e7a1e154f470e19c709a00a8768df348ba5fc43)

## 许可证与署名

Atoll 派生部分按 GPL v3 或更高版本提供，SwiftTerm 保留 MIT 许可证和原作者声明。许可证、Atoll 与 boring.notch 的署名及修改记录随源码与应用包提供。转发应用包时请同时提供完整的对应源码和构建脚本。 [Atoll LICENSE](https://github.com/Ebullioscopic/Atoll/blob/v2.3.3/LICENSE) · [SwiftTerm LICENSE](https://github.com/migueldeicaza/SwiftTerm/blob/8e7a1e154f470e19c709a00a8768df348ba5fc43/LICENSE)

## 本机验证

在 M5 MacBook Air（macOS 27.3）上使用 Command Line Tools 构建和临时签名，验证了 `.app` 的启动、菜单栏常驻和退出。实机集成测试确认了物理刘海定位、悬停展开、移出收起、终端键盘焦点、真实 shell 命令、会话和滚动记录保留，以及重启后旧进程被回收。

集成测试使用程序模拟鼠标位置和按键。手动鼠标操作、全屏空间、多显示器及其他 macOS 版本仍待验证。
