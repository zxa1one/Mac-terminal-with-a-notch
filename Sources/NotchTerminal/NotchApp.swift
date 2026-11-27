// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit

@main
@MainActor
enum NotchApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = NotchAppDelegate()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
private final class NotchAppDelegate: NSObject, NSApplicationDelegate {
    private let notch = NotchController()
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        installMenus()
        notch.start()
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        notch.updateDisplay()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        notch.expand()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        notch.stop()
    }

    private func installMenus() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "terminal", accessibilityDescription: "Notch Terminal")
        item.button?.toolTip = "Notch Terminal"

        let statusMenu = NSMenu()
        statusMenu.addItem(withTitle: "打开终端", action: #selector(openTerminal), keyEquivalent: "").target = self
        statusMenu.addItem(withTitle: "打开文件架", action: #selector(openFileShelf), keyEquivalent: "").target = self
        statusMenu.addItem(withTitle: "打开正在播放", action: #selector(openNowPlaying), keyEquivalent: "").target = self
        statusMenu.addItem(.separator())
        statusMenu.addItem(withTitle: "退出 Notch Terminal", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = statusMenu
        statusItem = item

        let mainMenu = NSMenu()
        let applicationItem = NSMenuItem()
        let applicationMenu = NSMenu(title: "Notch Terminal")
        applicationMenu.addItem(withTitle: "收起面板", action: #selector(closePanel), keyEquivalent: "w").target = self
        applicationMenu.addItem(withTitle: "退出 Notch Terminal", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        applicationItem.submenu = applicationMenu
        mainMenu.addItem(applicationItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(withTitle: "复制", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "全选", action: #selector(NSResponder.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)
        NSApp.mainMenu = mainMenu
    }

    @objc private func openTerminal() { notch.expand(.terminal) }
    @objc private func openFileShelf() { notch.expand(.files) }
    @objc private func openNowPlaying() { notch.expand(.media) }
    @objc private func closePanel() { notch.collapse() }
}
