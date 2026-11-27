// SPDX-License-Identifier: GPL-3.0-or-later
// Adapts Atoll's TerminalManager and its SwiftTerm delegate.
// Copyright (C) 2024-2026 Atoll Contributors. Modified 2026-11-27.

import AppKit
import Combine
import Darwin
import SwiftTerm

/// Keeps SwiftTerm at its last valid size through transient SwiftUI layouts.
final class StableTerminalContainerView: NSView {
    var terminalFrame: CGRect? {
        guard bounds.width >= 20, bounds.height >= 20 else { return nil }
        return bounds.insetBy(dx: 6, dy: 6)
    }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        guard let frame = terminalFrame, let terminal = subviews.first, terminal.frame != frame else { return }
        terminal.frame = frame
    }
}

@MainActor
final class TerminalSession: NSObject, ObservableObject, LocalProcessTerminalViewDelegate {
    @Published private(set) var title = "终端"
    @Published private(set) var status: String?
    let container = StableTerminalContainerView(frame: .zero)
    private var terminalView: LocalProcessTerminalView?
    private var awaitingProcessExit = false

    func startIfNeeded() {
        guard terminalView == nil else { return }
        let frame = container.terminalFrame ?? CGRect(x: 0, y: 0, width: 600, height: 280)
        let view = LocalProcessTerminalView(frame: frame)
        view.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        view.nativeForegroundColor = .white
        view.nativeBackgroundColor = .black
        view.caretColor = .selectedControlColor
        view.caretViewTracksFocus = false
        view.getTerminal().setCursorStyle(.blinkBlock)
        view.getTerminal().buffer.changeHistorySize(1000)
        view.getTerminal().options.scrollback = 1000
        view.optionAsMetaKey = true
        view.allowMouseReporting = true
        view.useBrightColors = true
        view.processDelegate = self
        terminalView = view
        container.addSubview(view)

        let shell = loginShell()
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var environment = ProcessInfo.processInfo.environment
        environment["TERM"] = "xterm-256color"
        environment["LANG"] = environment["LANG"] ?? "en_US.UTF-8"
        environment["SHELL"] = shell
        environment["HOME"] = home
        environment.removeValue(forKey: "TERM_PROGRAM")
        view.startProcess(
            executable: shell,
            environment: environment.map { "\($0.key)=\($0.value)" },
            execName: "-" + URL(fileURLWithPath: shell).lastPathComponent,
            currentDirectory: home
        )
        awaitingProcessExit = view.process.shellPid > 0
        if !awaitingProcessExit { status = "无法启动 shell" }
    }

    func focus(in window: NSWindow) -> Bool {
        guard let terminalView, terminalView.window === window else { return false }
        terminalView.needsDisplay = true
        return window.firstResponder === terminalView || window.makeFirstResponder(terminalView)
    }

    func restart() {
        stop()
        title = "终端"
        status = nil
        startIfNeeded()
        if let window = container.window, window.isKeyWindow { _ = focus(in: window) }
    }

    func stop() {
        guard let view = terminalView else { return }
        view.processDelegate = nil
        if awaitingProcessExit {
            let pid = view.process.shellPid
            view.terminate()
            // Interactive shells can ignore SIGTERM. SIGHUP lets them handle a terminal close.
            kill(pid, SIGHUP)
            // SwiftTerm cancels its exit monitor on explicit termination, so reap our child here.
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + .milliseconds(200)) {
                var code: Int32 = 0
                var result: pid_t
                repeat { result = waitpid(pid, &code, WNOHANG) } while result == -1 && errno == EINTR
                guard result == 0 else { return }
                // The PID still belongs to an unreaped child if waitpid returned zero.
                kill(pid, SIGKILL)
                while waitpid(pid, &code, 0) == -1 && errno == EINTR {}
            }
        }
        awaitingProcessExit = false
        view.removeFromSuperview()
        terminalView = nil
    }

    nonisolated func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}
    nonisolated func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    nonisolated func setTerminalTitle(source: LocalProcessTerminalView, title: String) {
        MainActor.assumeIsolated {
            guard source === terminalView else { return }
            self.title = title.isEmpty ? "终端" : title
        }
    }

    nonisolated func processTerminated(source: TerminalView, exitCode: Int32?) {
        // LocalProcessTerminalView uses SwiftTerm's main-queue process monitor.
        MainActor.assumeIsolated {
            guard source === terminalView else { return }
            awaitingProcessExit = false
            status = "会话已结束 · 点击右侧重新启动"
        }
    }

    private func loginShell() -> String {
        if let entry = getpwuid(getuid()), let path = entry.pointee.pw_shell {
            let shell = String(cString: path)
            if shell.hasPrefix("/"), FileManager.default.isExecutableFile(atPath: shell) { return shell }
        }
        return "/bin/zsh"
    }
}
