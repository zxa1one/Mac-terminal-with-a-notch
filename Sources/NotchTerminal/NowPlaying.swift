// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import CoreAudio
import ImageIO
import SwiftUI

enum MediaCommand: Int {
    case play = 0
    case pause = 1
    case toggle = 2
    case next = 4
    case previous = 5
}

struct MediaTrack: Decodable {
    let title: String?
    let artist: String?
    let album: String?
    let artworkData: String?
    let bundleIdentifier: String?
    let parentApplicationBundleIdentifier: String?
    let playing: Bool?
    let playbackRate: Double?
    let durationMicros: Double?
    let elapsedTimeMicros: Double?
    let timestampEpochMicros: Double?
    private let supportedCommands: [Capability]?

    private struct Capability: Decodable {
        let id: Int
        let enabled: Bool?
    }

    var applicationID: String? { parentApplicationBundleIdentifier ?? bundleIdentifier }
    var isPlaying: Bool { playing == true }

    @MainActor
    var applicationName: String {
        mediaApplicationName(for: applicationID) ?? applicationID ?? "播放器"
    }

    var playPauseCommand: MediaCommand? {
        let command: MediaCommand = isPlaying ? .pause : .play
        if supports(command) { return command }
        return supports(.toggle) ? .toggle : nil
    }

    func supports(_ command: MediaCommand) -> Bool {
        guard let supportedCommands else { return command == .play || command == .pause }
        return supportedCommands.contains { $0.id == command.rawValue && $0.enabled == true }
    }

    func progress(at date: Date) -> Double? {
        guard let durationMicros, durationMicros > 0, let elapsedTimeMicros else { return nil }
        let rate = isPlaying ? max(0, playbackRate ?? 1) : 0
        let timeSinceUpdate = timestampEpochMicros.map { max(0, date.timeIntervalSince1970 * 1_000_000 - $0) } ?? 0
        return min(1, max(0, (elapsedTimeMicros + timeSinceUpdate * rate) / durationMicros))
    }
}

@MainActor
final class NowPlaying: ObservableObject {
    enum State {
        case loading, ready, unavailable
    }

    @Published private(set) var state: State = .loading
    @Published private(set) var track: MediaTrack?
    @Published private(set) var artwork: NSImage?
    @Published private(set) var audioOutputs: [String] = []
    @Published private(set) var isSendingCommand = false
    @Published private(set) var commandError: String?

    private let bundle: Bundle
    private var stream: Process?
    private var streamTask: Task<Void, Never>?
    private var audioTask: Task<Void, Never>?
    private var commandProcess: Process?

    init(bundle: Bundle = .main) {
        self.bundle = bundle
    }

    func start() {
        guard audioTask == nil else { return }
        state = .loading
        audioTask = Task { [weak self] in
            while !Task.isCancelled, self != nil {
                self?.refreshAudioOutputs()
                try? await Task.sleep(for: .seconds(2))
            }
        }

        guard let process = adapterProcess("stream", "--no-diff", "--micros", "--debounce=120", "--allow-missing-title") else {
            state = .unavailable
            return
        }
        let output = Pipe()
        process.standardOutput = output
        do {
            try process.run()
        } catch {
            state = .unavailable
            return
        }

        stream = process
        let reader = output.fileHandleForReading
        streamTask = Task { [weak self] in
            defer { try? reader.close() }
            let decoder = JSONDecoder()
            do {
                for try await line in reader.bytes.lines {
                    guard !Task.isCancelled, self?.stream === process else { return }
                    guard let event = try? decoder.decode(StreamEvent.self, from: Data(line.utf8)),
                          event.type == "data", !event.diff else { continue }
                    self?.receive(event.payload)
                }
            } catch {}
            guard let self, self.stream === process else { return }
            self.stream = nil
            self.streamTask = nil
            if process.isRunning { process.terminate() }
            self.track = nil
            self.artwork = nil
            self.state = .unavailable
            self.refreshAudioOutputs()
        }
    }

    func stop() {
        audioTask?.cancel()
        audioTask = nil
        streamTask?.cancel()
        streamTask = nil
        let previousStream = stream
        stream = nil
        if let previousStream, previousStream.isRunning { previousStream.terminate() }
        track = nil
        artwork = nil
        audioOutputs = []
        commandError = nil
    }

    func send(_ command: MediaCommand) {
        guard !isSendingCommand, track?.supports(command) == true,
              let process = adapterProcess("send", String(command.rawValue)) else { return }
        commandError = nil
        process.standardOutput = FileHandle.nullDevice
        process.terminationHandler = { [weak self] process in
            Task { @MainActor in
                guard let self, self.commandProcess === process else { return }
                self.commandProcess = nil
                self.isSendingCommand = false
                if process.terminationStatus != 0, self.audioTask != nil {
                    self.commandError = "播放器未接受这项操作"
                }
            }
        }
        do {
            try process.run()
            commandProcess = process
            isSendingCommand = true
        } catch {
            commandError = "无法控制当前播放器"
        }
    }

    private struct StreamEvent: Decodable {
        let type: String
        let diff: Bool
        let payload: MediaTrack
    }

    private func receive(_ payload: MediaTrack) {
        let next = payload.applicationID == nil ? nil : payload
        if track?.applicationID != next?.applicationID { commandError = nil }
        if track?.artworkData != next?.artworkData { artwork = Self.thumbnail(next?.artworkData) }
        let playingChanged = track?.isPlaying != next?.isPlaying
        track = next
        if state != .ready { state = .ready }
        if playingChanged { refreshAudioOutputs() }
    }

    private func refreshAudioOutputs() {
        let outputs = track?.isPlaying == true ? [] : Self.currentAudioOutputs(excluding: track?.applicationID)
        if audioOutputs != outputs { audioOutputs = outputs }
    }

    private func adapterProcess(_ arguments: String...) -> Process? {
        guard let script = bundle.url(forResource: "mediaremote-adapter", withExtension: "pl"),
              let framework = bundle.privateFrameworksURL?.appendingPathComponent("MediaRemoteAdapter.framework"),
              FileManager.default.fileExists(atPath: framework.path) else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = [script.path, framework.path] + arguments
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        return process
    }

    private static func thumbnail(_ base64: String?) -> NSImage? {
        guard let base64, base64.utf8.count <= 8_000_000, let data = Data(base64Encoded: base64),
              let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 192,
        ] as CFDictionary
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return NSImage(cgImage: image, size: .zero)
    }

    private static func currentAudioOutputs(excluding selectedID: String?) -> [String] {
        guard #available(macOS 15, *), let processes = try? AudioHardwareSystem.shared.processes else { return [] }
        var names = Set<String>()
        for process in processes where (try? process.isRunningOutput) == true {
            guard let pid = try? process.pid else { continue }
            let application = NSRunningApplication(processIdentifier: pid)
            guard let bundleID = application?.bundleIdentifier ?? (try? process.bundleID),
                  bundleID != selectedID,
                  let name = mediaApplicationName(for: bundleID, running: application) else { continue }
            names.insert(name)
        }
        return names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}

@MainActor
private func mediaApplicationName(for bundleID: String?, running: NSRunningApplication? = nil) -> String? {
    guard let bundleID else { return nil }
    if bundleID == "com.apple.Music" { return "Apple Music" }
    if bundleID.localizedCaseInsensitiveContains("qqmusic") { return "QQ 音乐" }

    let application = running ?? NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first
    if let name = application?.localizedName { return name }
    return NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)?
        .deletingPathExtension().lastPathComponent
}
