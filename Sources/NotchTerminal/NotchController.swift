// SPDX-License-Identifier: GPL-3.0-or-later
// Adapts Atoll's ContentView hover handling and DynamicIslandWindow.
// Copyright (C) 2024-2026 Atoll Contributors. Modified 2026-11-28.

import AppKit
import SwiftUI

@MainActor
final class NotchController: NSObject, NSWindowDelegate, NSDraggingDestination {
    private let panel = NotchPanel()
    private let presentation = NotchPresentation()
    private let terminal = TerminalSession()
    private let shelf = FileShelf()
    private let media = NowPlaying()
    private var swipe = NotchSwipe()
    private var mouseMonitors: [Any] = []
    private var pointerTask: Task<Void, Never>?
    private var focusTask: Task<Void, Never>?
    private var hasEnteredExpandedSurface = false
    private var waitForPointerExit = false
    private var expansion = 0
    private var tabSelection = 0

    func start() {
        let host = NotchHostingView(rootView: NotchContent(
            presentation: presentation,
            terminal: terminal,
            shelf: shelf,
            media: media,
            selectTab: { [weak self] tab in self?.selectTab(tab) },
            fileDragMoved: { [weak self] point in self?.updatePointer(at: point) }
        ))
        host.sizingOptions = []
        panel.contentView = host
        panel.delegate = self
        panel.registerForDraggedTypes([.fileURL])
        updateDisplay()

        let events: NSEvent.EventTypeMask = [
            .mouseMoved, .leftMouseDown, .rightMouseDown, .otherMouseDown,
            .leftMouseUp, .rightMouseUp, .otherMouseUp, .scrollWheel,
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
        panel.setFrame(layout.windowFrame(for: presentation.phase), display: true)
        if presentation.phase != .expanded { panel.ignoresMouseEvents = false }
        panel.orderFrontRegardless()
        updatePointer(at: NSEvent.mouseLocation)
    }

    func expand(_ tab: NotchTab = .terminal) {
        guard let layout = presentation.layout else { return }
        cancelPointerTask()
        let wasExpanded = presentation.phase == .expanded
        if !wasExpanded {
            expansion += 1
            hasEnteredExpandedSurface = presentation.isReceivingFiles || layout.containsExpandedSurface(NSEvent.mouseLocation)
            panel.setFrame(layout.windowFrame(for: .expanded), display: true)
            panel.ignoresMouseEvents = !hasEnteredExpandedSurface
            withAnimation(animation(.spring(response: 0.42, dampingFraction: 0.8))) {
                presentation.phase = .expanded
            }
        }
        selectTab(tab, animated: wasExpanded && !presentation.isReceivingFiles)
    }

    func collapse() {
        cancelPointerTask()
        guard presentation.phase != .closed else { return }
        if let layout = presentation.layout {
            waitForPointerExit = layout.containsHoverPoint(NSEvent.mouseLocation, phase: .hovering)
        }

        let wasExpanded = presentation.phase == .expanded
        presentation.isReceivingFiles = false
        swipe = NotchSwipe()
        media.stop()
        panel.ignoresMouseEvents = true
        releaseTerminalFocus()

        let transition = wasExpanded ? Animation.spring(response: 0.45, dampingFraction: 1) : .bouncy.speed(1.2)
        let currentExpansion = expansion
        withAnimation(animation(transition), completionCriteria: .logicallyComplete) {
            presentation.phase = .closed
        } completion: { [weak self] in
            guard let self, self.expansion == currentExpansion,
                  self.presentation.phase != .expanded, let layout = self.presentation.layout else { return }
            self.panel.setFrame(layout.windowFrame(for: self.presentation.phase), display: true)
            // The compact window remains available as a file drop target while closed.
            self.panel.ignoresMouseEvents = false
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        if panel.acceptsTerminalInput { collapse() }
    }

    func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        fileDropOperation(sender)
    }

    func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        fileDropOperation(sender)
    }

    func draggingExited(_ sender: NSDraggingInfo?) {
        endReceivingFiles(at: NSEvent.mouseLocation)
    }

    func draggingEnded(_ sender: NSDraggingInfo) {
        endReceivingFiles(at: NSEvent.mouseLocation)
    }

    func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        fileDropOperation(sender) == .copy
    }

    func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard fileDropOperation(sender) == .copy else { return false }
        let added = shelf.add(from: sender.draggingPasteboard)
        endReceivingFiles(at: panel.convertPoint(toScreen: sender.draggingLocation))
        return added
    }

    private func fileDropOperation(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard let layout = presentation.layout, sender.draggingSourceOperationMask.contains(.copy),
              sender.draggingPasteboard.availableType(from: [.fileURL]) != nil else { return [] }

        let point = panel.convertPoint(toScreen: sender.draggingLocation)
        let phase = presentation.phase
        let isInside = phase == .expanded
            ? layout.containsExpandedSurface(point)
            : layout.containsHoverPoint(point, phase: phase)
        guard isInside else {
            endReceivingFiles(at: point)
            return []
        }

        if !presentation.isReceivingFiles {
            presentation.isReceivingFiles = true
            expand(.files)
        }
        return .copy
    }

    private func endReceivingFiles(at point: CGPoint) {
        guard presentation.isReceivingFiles else { return }
        presentation.isReceivingFiles = false
        updatePointer(at: point)
    }

    func stop() {
        cancelPointerTask()
        focusTask?.cancel()
        mouseMonitors.forEach(NSEvent.removeMonitor)
        mouseMonitors.removeAll()
        panel.unregisterDraggedTypes()
        panel.delegate = nil
        panel.orderOut(nil)
        media.stop()
        terminal.stop()
    }

    private func handle(_ event: NSEvent) -> Bool {
        guard let layout = presentation.layout else { return false }
        let point = NSEvent.mouseLocation
        switch event.type {
        case .scrollWheel:
            return handleSwipe(event, at: point, layout: layout)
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

    private func handleSwipe(_ event: NSEvent, at point: CGPoint, layout: NotchLayout) -> Bool {
        guard presentation.phase == .expanded, !presentation.isReceivingFiles,
              NSEvent.pressedMouseButtons == 0, layout.containsExpandedSurface(point) else {
            swipe = NotchSwipe()
            return false
        }
        guard event.hasPreciseScrollingDeltas, event.momentumPhase.isEmpty else { return false }
        // Normalize to the physical movement of the fingers for either scroll setting.
        let horizontal = event.isDirectionInvertedFromDevice ? -event.scrollingDeltaX : event.scrollingDeltaX
        switch swipe.update(horizontal: horizontal, vertical: event.scrollingDeltaY, phase: event.phase) {
        case .pass:
            return false
        case .consume:
            return true
        case .move(let direction):
            if let nextTab = NotchTab(rawValue: presentation.tab.rawValue + direction.rawValue) {
                selectTab(nextTab)
            }
            return true
        }
    }

    private func updatePointer(at point: CGPoint) {
        guard let layout = presentation.layout else { return }
        if presentation.phase == .expanded {
            if layout.containsExpandedSurface(point) {
                hasEnteredExpandedSurface = true
                panel.ignoresMouseEvents = false
                cancelPointerTask()
            } else if canCollapseForPointerExit {
                panel.ignoresMouseEvents = true
                if hasEnteredExpandedSurface, pointerTask == nil {
                    afterPointerDelay(.milliseconds(100)) { controller in
                        guard controller.presentation.phase == .expanded else { return }
                        if layout.containsExpandedSurface(NSEvent.mouseLocation) {
                            controller.panel.ignoresMouseEvents = false
                        } else if controller.canCollapseForPointerExit {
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
        panel.setFrame(layout.windowFrame(for: .hovering), display: true)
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

    private var canCollapseForPointerExit: Bool {
        !presentation.isReceivingFiles && (presentation.tab == .files || NSEvent.pressedMouseButtons == 0)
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

    private func selectTab(_ tab: NotchTab, animated: Bool = true) {
        if presentation.tab != tab {
            tabSelection += 1
            let currentSelection = tabSelection
            let transition = animated ? animation(.easeInOut(duration: 0.42)) : nil
            withAnimation(transition, completionCriteria: .logicallyComplete) {
                presentation.tab = tab
            } completion: { [weak self] in
                guard let self, self.tabSelection == currentSelection,
                      self.presentation.phase == .expanded, self.presentation.tab != .media else { return }
                // Keep the media content visible while its page slides away.
                self.media.stop()
            }
        }
        switch tab {
        case .terminal:
            panel.acceptsTerminalInput = true
            terminal.startIfNeeded()
            focusTerminal()
        case .files:
            releaseTerminalFocus()
        case .media:
            releaseTerminalFocus()
            media.start()
        }
    }

    private func releaseTerminalFocus() {
        focusTask?.cancel()
        panel.acceptsTerminalInput = false
        _ = panel.makeFirstResponder(nil)
        if panel.isKeyWindow && !presentation.isReceivingFiles {
            // Ordering out returns keyboard focus to the app behind the panel.
            panel.orderOut(nil)
            panel.orderFrontRegardless()
        }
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

private final class NotchHostingView: NSHostingView<NotchContent> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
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
