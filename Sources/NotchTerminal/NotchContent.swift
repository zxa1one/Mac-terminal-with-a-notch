// SPDX-License-Identifier: GPL-3.0-or-later
// Adapts Atoll's ContentView, NotchTerminalView and sizing/matters.swift.
// Copyright (C) 2024-2026 Atoll Contributors. Modified 2026-11-28.

import AppKit
import SwiftUI

enum NotchPhase {
    case closed, hovering, expanded

    var shape: NotchShape {
        if self == .expanded {
            let radius: CGFloat = 24
            return NotchShape(topInset: radius, topCornerHeight: radius, bottomCornerRadius: radius)
        }
        return NotchShape(topInset: -6, topCornerHeight: 4, bottomCornerRadius: 14)
    }
}

enum NotchTab: Int {
    case files, terminal, media
}

struct NotchLayout: Equatable {
    let screen: CGRect
    let hasPhysicalNotch: Bool
    let closed: CGSize
    let expanded: CGSize

    init(screen: NSScreen) {
        self.screen = screen.frame
        let notchHeight = screen.safeAreaInsets.top
        hasPhysicalNotch = notchHeight > 0
        var notchWidth: CGFloat = 150
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            notchWidth = screen.frame.width - left.width - right.width + 4
        }
        let menuHeight = max(NSStatusBar.system.thickness, screen.frame.maxY - screen.visibleFrame.maxY)
        closed = CGSize(width: notchWidth.rounded(), height: (hasPhysicalNotch ? notchHeight : menuHeight).rounded())
        expanded = CGSize(
            width: min(560, screen.frame.width - 36).rounded(),
            height: max(closed.height + 100, (screen.visibleFrame.height * 0.32).rounded())
        )
    }

    func surfaceSize(_ phase: NotchPhase) -> CGSize {
        switch phase {
        case .closed: closed
        case .hovering: CGSize(width: closed.width + 8, height: closed.height + 8)
        case .expanded: expanded
        }
    }

    func surfaceFrame(_ phase: NotchPhase) -> CGRect {
        topFrame(surfaceSize(phase))
    }

    func windowFrame(for phase: NotchPhase) -> CGRect {
        let size = surfaceSize(phase)
        if phase == .closed { return topFrame(size).integral }
        // Make room for the shadow and the spring's brief overshoot.
        let padding: CGFloat = phase == .expanded ? 30 : 18
        return topFrame(CGSize(width: size.width + padding * 2, height: size.height + padding)).integral
    }

    func containsExpandedSurface(_ point: CGPoint) -> Bool {
        let rect = surfaceFrame(.expanded)
        guard containsHoverPoint(point, phase: .expanded) else { return false }
        let localPoint = CGPoint(x: point.x - rect.minX, y: max(0.01, rect.maxY - point.y))
        return NotchPhase.expanded.shape.path(in: CGRect(origin: .zero, size: rect.size)).contains(localPoint)
    }

    func containsHoverPoint(_ point: CGPoint, phase: NotchPhase) -> Bool {
        let rect = surfaceFrame(phase)
        return (rect.minX...rect.maxX).contains(point.x) && (rect.minY...rect.maxY).contains(point.y)
    }

    private func topFrame(_ size: CGSize) -> CGRect {
        CGRect(x: screen.midX - size.width / 2, y: screen.maxY - size.height, width: size.width, height: size.height)
    }
}

@MainActor
final class NotchPresentation: ObservableObject {
    @Published var phase: NotchPhase = .closed
    @Published var layout: NotchLayout?
    @Published var tab: NotchTab = .terminal
    @Published var isReceivingFiles = false
}

struct NotchContent: View {
    @ObservedObject var presentation: NotchPresentation
    let terminal: TerminalSession
    let shelf: FileShelf
    let media: NowPlaying
    let selectTab: (NotchTab) -> Void
    let fileDragMoved: (CGPoint) -> Void

    var body: some View {
        GeometryReader { viewport in
            if let layout = presentation.layout {
                let phase = presentation.phase
                let size = layout.surfaceSize(phase)

                ZStack(alignment: .top) {
                    Color.black
                    NotchPanelContent(terminal: terminal, shelf: shelf, media: media, tab: presentation.tab,
                                      isReceivingFiles: presentation.isReceivingFiles,
                                      selectTab: selectTab, fileDragMoved: fileDragMoved)
                        .padding(.top, layout.closed.height)
                        .padding([.horizontal, .bottom], 12)
                        .opacity(phase == .expanded ? 1 : 0)
                        .allowsHitTesting(phase == .expanded)
                        .accessibilityHidden(phase != .expanded)
                }
                // Animate a mask instead of resizing the embedded terminal and its PTY.
                .frame(width: layout.expanded.width, height: layout.expanded.height, alignment: .top)
                .mask(alignment: .top) {
                    phase.shape.frame(width: size.width, height: size.height)
                }
                .compositingGroup()
                .shadow(color: phase == .closed ? .clear : .black.opacity(0.6), radius: 10)
                .opacity(phase == .closed && layout.hasPhysicalNotch ? 0 : 1)
                // The host window narrows on collapse while the terminal keeps its expanded dimensions.
                .position(x: viewport.size.width / 2, y: layout.expanded.height / 2)
            }
        }
        .preferredColorScheme(.dark)
    }
}

private struct NotchPanelContent: View {
    @ObservedObject var terminal: TerminalSession
    let shelf: FileShelf
    let media: NowPlaying
    let tab: NotchTab
    let isReceivingFiles: Bool
    let selectTab: (NotchTab) -> Void
    let fileDragMoved: (CGPoint) -> Void
    private let tabHeight: CGFloat = 25
    private let tabWidth: CGFloat = 92
    private let tabSpacing: CGFloat = 5

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                tabStrip
                Spacer()

                if tab == .terminal {
                    if terminal.status != nil || terminal.title != "终端" {
                        Text(terminal.status ?? terminal.title)
                            .font(.system(size: 11, weight: .medium))
                            .lineLimit(1)
                    }

                    Button(action: terminal.restart) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 10))
                            .frame(width: 24, height: tabHeight)
                    }
                    .buttonStyle(.plain)
                    .help("重新启动 shell")
                    .accessibilityLabel("重新启动 shell")
                }
            }
            .frame(height: tabHeight)
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.top, 6)
            .padding(.bottom, 4)

            Divider().padding(.horizontal, 8)

            ZStack {
                page(.files) {
                    FileShelfView(shelf: shelf, isReceivingFiles: isReceivingFiles, dragMoved: fileDragMoved)
                }
                page(.terminal) {
                    TerminalHost(container: terminal.container)
                        .clipShape(.rect(topLeadingRadius: 6, bottomLeadingRadius: 16, bottomTrailingRadius: 16, topTrailingRadius: 6))
                }
                page(.media) {
                    NowPlayingView(media: media)
                }
            }
            .clipped()
            .padding(.top, 4)
            .padding([.horizontal, .bottom], 8)
        }
    }

    private var tabStrip: some View {
        HStack(spacing: tabSpacing) {
            tabButton(.files, title: "文件架", systemImage: "tray")
            tabButton(.terminal, title: "终端", systemImage: "terminal")
            tabButton(.media, title: "正在播放", systemImage: "play.circle")
        }
        .fixedSize()
        .background(alignment: .leading) {
            RoundedRectangle(cornerRadius: 7)
                .fill(.white.opacity(0.14))
                .frame(width: tabWidth, height: tabHeight)
                .offset(x: CGFloat(tab.rawValue) * (tabWidth + tabSpacing))
                .allowsHitTesting(false)
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func tabButton(_ buttonTab: NotchTab, title: String, systemImage: String) -> some View {
        Button { selectTab(buttonTab) } label: {
            Label(title, systemImage: systemImage)
                .font(.system(size: 12, weight: .medium))
                .frame(width: tabWidth, height: tabHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white.opacity(tab == buttonTab ? 1 : 0.6))
        .accessibilityAddTraits(tab == buttonTab ? .isSelected : [])
    }

    private func page<Content: View>(_ page: NotchTab, @ViewBuilder content: () -> Content) -> some View {
        let selected = tab == page
        return content()
            .offset(x: CGFloat(page.rawValue - tab.rawValue) * 26)
            .opacity(selected ? 1 : 0)
            .allowsHitTesting(selected)
            .accessibilityHidden(!selected)
    }
}

private struct TerminalHost: NSViewRepresentable {
    let container: NSView

    func makeNSView(context: Context) -> NSView { container }
    func updateNSView(_ view: NSView, context: Context) {}
}
