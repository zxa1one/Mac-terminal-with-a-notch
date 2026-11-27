// SPDX-License-Identifier: GPL-3.0-or-later
// Adapts Atoll's ContentView hover handling and DynamicIslandWindow.
// Copyright (C) 2024-2026 Atoll Contributors. Modified 2026-11-27.

import AppKit
import SwiftUI

@MainActor
final class NotchController: NSObject, NSWindowDelegate {
    private let panel = NotchPanel()
    private let presentation = NotchPresentation()
    private let terminal = TerminalSession()
    private var mouseMonitors: [Any] = []
    private var pointerTask: Task<Void, Never>?
    private var focusTask: Task<Void, Never>?
    private var hasEnteredExpandedSurface = false
    private var waitForPointerExit = false
    private var expansion = 0

    func start() {
        let host = NSHostingView(rootView: NotchContent(presentation: presentation, terminal: terminal))
        host.sizingOptions = []
        panel.contentView = host
        panel.delegate = self
        updateDisplay()

        let events: NSEvent.EventTypeMask = [
            .mouseMoved, .leftMouseDown, .rightMouseDown, .otherMouseDown,
            .leftMouseUp, .rightMouseUp, .otherMouseUp,
        ]
        // The global monitor sees the menu bar and other apps; the local one sees our panel.
        if let global = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { [weak self] event in
            _ = self?.handle(event)
        }) {
            mouseMonitors.append(global)
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: events) { [weak self] event in
            self?.handle(event) == true ? nil : event
        }
        if let local { mouseMonitors.append(local) }
    }

    func updateDisplay() {
        let screen = NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main
        let layout = screen.map(NotchLayout.init)
        guard presentation.layout != layout else { return }
        cancelPointerTask()
        if presentation.phase == .hovering { presentation.phase = .closed }
        presentation.layout = layout
        guard let layout else {
            collapse()
            panel.orderOut(nil)
            return
        }
        panel.setFrame(layout.windowFrame(expanded: presentation.phase == .expanded), display: true)
        panel.orderFrontRegardless()
        updatePointer(at: NSEvent.mouseLocation)
    }

    func expand() {
        guard let layout = presentation.layout else { return }
        cancelPointerTask()
        if presentation.phase != .expanded {
            expansion += 1
            hasEnteredExpandedSurface = layout.containsExpandedSurface(NSEvent.mouseLocation)
            panel.setFrame(layout.windowFrame(expanded: true), display: true)
            panel.acceptsTerminalInput = true
            panel.ignoresMouseEvents = !hasEnteredExpandedSurface
            withAnimation(animation(.spring(response: 0.42, dampingFraction: 0.8))) {
                presentation.phase = .expanded
            }
            terminal.startIfNeeded()
        }
        focusTerminal()
    }

    func collapse() {
        cancelPointerTask()
        guard presentation.phase != .closed else { return }
        if let layout = presentation.layout {
            waitForPointerExit = layout.containsHoverPoint(NSEvent.mouseLocation, phase: .hovering)
        }

        let wasExpanded = presentation.phase == .expanded
        focusTask?.cancel()
        panel.acceptsTerminalInput = false
        panel.ignoresMouseEvents = true
        _ = panel.makeFirstResponder(nil)
        if panel.isKeyWindow {
            // Ordering out returns keyboard focus to the app behind this nonactivating panel.
            panel.orderOut(nil)
            panel.orderFrontRegardless()
        }

        let transition = wasExpanded ? Animation.spring(response: 0.45, dampingFraction: 1) : .bouncy.speed(1.2)
        let currentExpansion = expansion
        withAnimation(animation(transition), completionCriteria: .logicallyComplete) {
            presentation.phase = .closed
        } completion: { [weak self] in
            guard let self, self.expansion == currentExpansion,
                  self.presentation.phase != .expanded, let layout = self.presentation.layout else { return }
            self.panel.setFrame(layout.windowFrame(expanded: false), display: true)
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        if panel.acceptsTerminalInput { collapse() }
    }

    func stop() {
        cancelPointerTask()
        focusTask?.cancel()
        mouseMonitors.forEach(NSEvent.removeMonitor)
        mouseMonitors.removeAll()
        panel.delegate = nil
        panel.orderOut(nil)
        terminal.stop()
    }

    private func handle(_ event: NSEvent) -> Bool {
        guard let layout = presentation.layout else { return false }
        let point = NSEvent.mouseLocation
        switch event.type {
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            if presentation.phase == .expanded {
                if !layout.containsExpandedSurface(point) { collapse() }
            } else if event.type == .leftMouseDown, event.window === panel,
                      layout.containsHoverPoint(point, phase: presentation.phase) {
                expand()
                return true
            }
        default:
            updatePointer(at: point)
        }
        return false
    }

    private func updatePointer(at point: CGPoint) {
        guard let layout = presentation.layout else { return }
        if presentation.phase == .expanded {
            if layout.containsExpandedSurface(point) {
                hasEnteredExpandedSurface = true
                panel.ignoresMouseEvents = false
                cancelPointerTask()
            } else if NSEvent.pressedMouseButtons == 0 {
                panel.ignoresMouseEvents = true
                if hasEnteredExpandedSurface, pointerTask == nil {
                    afterPointerDelay(.milliseconds(100)) { controller in
                        guard controller.presentation.phase == .expanded else { return }
                        if layout.containsExpandedSurface(NSEvent.mouseLocation) {
                            controller.panel.ignoresMouseEvents = false
                        } else if NSEvent.pressedMouseButtons == 0 {
                            controller.collapse()
                        }
                    }
                }
            }
            return
        }

        let phase = presentation.phase
        let hitPhase: NotchPhase = waitForPointerExit ? .hovering : phase
        guard layout.containsHoverPoint(point, phase: hitPhase) else {
            waitForPointerExit = false
            if phase == .hovering { collapse() }
            return
        }
        guard phase == .closed, !waitForPointerExit, NSEvent.pressedMouseButtons == 0 else { return }
        panel.ignoresMouseEvents = false
        withAnimation(animation(.bouncy.speed(1.2))) { presentation.phase = .hovering }
        afterPointerDelay(.milliseconds(300)) { controller in
            guard controller.presentation.phase == .hovering else { return }
            if layout.containsHoverPoint(NSEvent.mouseLocation, phase: .hovering), NSEvent.pressedMouseButtons == 0 {
                controller.expand()
            } else {
                controller.collapse()
            }
        }
    }

    private func afterPointerDelay(_ delay: Duration, action: @escaping @MainActor (NotchController) -> Void) {
        cancelPointerTask()
        pointerTask = Task { [weak self] in
            do { try await Task.sleep(for: delay) } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.pointerTask = nil
            action(self)
        }
    }

    private func cancelPointerTask() {
        pointerTask?.cancel()
        pointerTask = nil
    }

    private func focusTerminal() {
        focusTask?.cancel()
        panel.makeKeyAndOrderFront(nil)
        focusTask = Task { [weak self] in
            // The AppKit terminal may take a SwiftUI layout pass to attach on first open.
            for _ in 0..<5 {
                guard let self, !Task.isCancelled, self.presentation.phase == .expanded else { return }
                if self.terminal.focus(in: self.panel), self.panel.isKeyWindow { return }
                try? await Task.sleep(for: .milliseconds(35))
            }
        }
    }

    private func animation(_ animation: Animation) -> Animation? {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : animation
    }
}

private final class NotchPanel: NSPanel {
    var acceptsTerminalInput = false

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 60),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
        )
        isFloatingPanel = true
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        isMovable = false
        hasShadow = false
        level = .mainMenu + 3
        animationBehavior = .none
        collectionBehavior = [.fullScreenAuxiliary, .canJoinAllSpaces, .ignoresCycle, .stationary]
        acceptsMouseMovedEvents = true
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { acceptsTerminalInput }
    override var canBecomeMain: Bool { false }
}
