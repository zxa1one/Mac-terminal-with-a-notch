// SPDX-License-Identifier: GPL-3.0-or-later
// Adapts Atoll's shelf file URL drag and drop. Modified 2026-11-27.
// Copyright (C) 2024-2026 Atoll Contributors.

import AppKit
import SwiftUI

@MainActor
final class FileShelf: ObservableObject {
    @Published private(set) var files: [URL] = []
    @Published private(set) var message: String?

    func add(from pasteboard: NSPasteboard) -> Bool {
        let objects = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) ?? []
        let urls = objects.compactMap { $0 as? URL }.filter(\.isFileURL)
        guard !urls.isEmpty else { return false }

        var existing = Set(files)
        let additions = urls.map(\.standardizedFileURL).filter { existing.insert($0).inserted }
        if !additions.isEmpty { files.append(contentsOf: additions) }
        message = nil
        return true
    }

    func remove(_ url: URL) {
        files.removeAll { $0 == url }
        message = nil
    }

    func clear() {
        files.removeAll()
        message = nil
    }

    func filesForDrag(_ urls: [URL]) -> [URL] {
        let available = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
        message = available.count == urls.count ? nil : "有文件已移动或不可用"
        return available
    }
}

struct FileShelfView: View {
    @ObservedObject var shelf: FileShelf
    let isReceivingFiles: Bool
    let dragMoved: (CGPoint) -> Void

    var body: some View {
        Group {
            if shelf.files.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray.and.arrow.down")
                        .font(.system(size: 24, weight: .light))
                    Text("从 Finder 或桌面拖文件到这里")
                        .font(.system(size: 12))
                }
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(shelf.files, id: \.self, content: fileRow)
                        }
                    }

                    HStack {
                        Label("拖出全部", systemImage: "arrow.up.right.square")
                            .font(.system(size: 11, weight: .medium))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
                            .overlay(dragHandle(for: shelf.files))
                        Text(shelf.message ?? "\(shelf.files.count) 个文件")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer()
                        Button("清空", action: shelf.clear)
                            .buttonStyle(.plain)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.white.opacity(isReceivingFiles ? 0.12 : 0.06), in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color.accentColor.opacity(isReceivingFiles ? 0.85 : 0), lineWidth: 1)
                .allowsHitTesting(false)
        }
    }

    private func fileRow(_ url: URL) -> some View {
        HStack(spacing: 6) {
            Label(url.lastPathComponent, systemImage: "doc")
                .font(.system(size: 12))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 6))
                .overlay(dragHandle(for: [url]))

            Button { shelf.remove(url) } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .medium))
                    .frame(width: 22, height: 24)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("从文件架移除")
            .accessibilityLabel("移除 \(url.lastPathComponent)")
        }
    }

    private func dragHandle(for urls: [URL]) -> some View {
        ShelfDragHandle(files: { shelf.filesForDrag(urls) }, dragMoved: dragMoved)
    }
}

private struct ShelfDragHandle: NSViewRepresentable {
    let files: () -> [URL]
    let dragMoved: (CGPoint) -> Void

    func makeNSView(context: Context) -> ShelfDragSourceView { ShelfDragSourceView() }

    func updateNSView(_ view: ShelfDragSourceView, context: Context) {
        view.files = files
        view.dragMoved = dragMoved
    }
}

final class ShelfDragSourceView: NSView, NSDraggingSource {
    var files: () -> [URL] = { [] }
    var dragMoved: (CGPoint) -> Void = { _ in }
    private var mouseDownEvent: NSEvent?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) { mouseDownEvent = event }
    override func mouseUp(with event: NSEvent) { mouseDownEvent = nil }

    override func mouseDragged(with event: NSEvent) {
        guard let initial = mouseDownEvent else { return }
        let start = initial.locationInWindow
        let current = event.locationInWindow
        guard hypot(start.x - current.x, start.y - current.y) >= 3 else { return }
        mouseDownEvent = nil

        let items = Self.draggingItems(for: files(), at: convert(start, from: nil))
        guard !items.isEmpty else { return }
        let session = beginDraggingSession(with: items, event: initial, source: self)
        session.draggingFormation = .stack
    }

    static func draggingItems(for urls: [URL], at point: CGPoint) -> [NSDraggingItem] {
        urls.map { url in
            let item = NSDraggingItem(pasteboardWriter: url as NSURL)
            let frame = NSRect(x: point.x - 16, y: point.y - 16, width: 32, height: 32)
            item.setDraggingFrame(frame, contents: NSWorkspace.shared.icon(forFile: url.path))
            return item
        }
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : []
    }

    func draggingSession(_ session: NSDraggingSession, movedTo screenPoint: NSPoint) {
        dragMoved(screenPoint)
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        dragMoved(screenPoint)
    }
}
