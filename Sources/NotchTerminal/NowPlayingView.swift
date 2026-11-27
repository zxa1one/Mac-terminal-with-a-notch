// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Use the property wrapper on Command Line Tools builds without SwiftUI macros.
private typealias HoverState = SwiftUI.State<Bool>

struct NowPlayingView: View {
    @ObservedObject var media: NowPlaying
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @HoverState private var isArtworkHovered = false

    var body: some View {
        Group {
            if let track = media.track {
                player(track)
            } else if !media.audioOutputs.isEmpty {
                status("音频输出", detail: outputNames, icon: "waveform")
            } else if media.state == .loading {
                ProgressView().controlSize(.small).accessibilityLabel("读取正在播放")
            } else if media.state == .unavailable {
                status("暂时无法读取「正在播放」", icon: "play.slash")
            } else {
                status("当前没有正在播放的媒体", icon: "music.note")
            }
        }
        .foregroundStyle(.white.opacity(0.64))
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
    }

    private var outputNames: String { media.audioOutputs.joined(separator: "、") }

    private func player(_ track: MediaTrack) -> some View {
        let application = track.applicationName
        let title = track.title.flatMap { $0.isEmpty ? nil : $0 }
        let detail = [track.artist, track.album].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        let source = [title == nil ? nil : application, track.isPlaying ? nil : "已暂停"]
            .compactMap { $0 }.joined(separator: " · ")
        return VStack(spacing: 8) {
            HStack(spacing: 12) {
                artwork

                VStack(alignment: .leading, spacing: 3) {
                    Text(title ?? application)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if !detail.isEmpty {
                        Text(detail)
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.78))
                            .lineLimit(1)
                    }
                    if !source.isEmpty {
                        Text(source)
                            .font(.system(size: 11))
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            progress(for: track)

            HStack(spacing: 16) {
                control("上一首", icon: "backward.fill", command: track.supports(.previous) ? .previous : nil)
                control(track.isPlaying ? "暂停" : "播放",
                        icon: track.isPlaying ? "pause.fill" : "play.fill",
                        command: track.playPauseCommand, prominent: true)
                control("下一首", icon: "forward.fill", command: track.supports(.next) ? .next : nil)
            }

            if let error = media.commandError {
                Text(error).font(.system(size: 11)).lineLimit(1)
            } else if !media.audioOutputs.isEmpty {
                Text("音频输出 · \(outputNames)").font(.system(size: 11)).lineLimit(1)
            }
        }
    }

    private var artwork: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return ZStack {
            shape.fill(.white.opacity(0.08))
            if let image = media.artwork {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: 22))
            }
        }
        .frame(width: 58, height: 58)
        .clipShape(shape)
        .overlay { shape.strokeBorder(.white.opacity(0.09)).allowsHitTesting(false) }
        .scaleEffect(isArtworkHovered && !reduceMotion ? 1.04 : 1)
        .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82), value: isArtworkHovered)
        .contentShape(shape)
        .onHover { isArtworkHovered = $0 }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func progress(for track: MediaTrack) -> some View {
        if track.progress(at: .now) != nil {
            TimelineView(.periodic(from: .now, by: track.isPlaying ? 1 : 60)) { context in
                let fraction = track.progress(at: context.date) ?? 0
                GeometryReader { bar in
                    Capsule().fill(.white.opacity(0.14))
                        .overlay(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.8))
                                .frame(width: bar.size.width * fraction)
                        }
                }
                .frame(height: 4)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("播放进度")
                .accessibilityValue(fraction.formatted(.percent.precision(.fractionLength(0))))
            }
        }
    }

    private func control(_ label: String, icon: String, command: MediaCommand?, prominent: Bool = false) -> some View {
        Button {
            if let command { media.send(command) }
        } label: {
            Image(systemName: icon)
                .font(.system(size: prominent ? 15 : 12, weight: .semibold))
        }
        .buttonStyle(PlaybackButtonStyle(prominent: prominent))
        .disabled(command == nil || media.isSendingCommand)
        .accessibilityLabel(label)
        .help(label)
    }

    private func status(_ title: String, detail: String? = nil, icon: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 22)).accessibilityHidden(true)
            Text(title).font(.system(size: 12))
            if let detail {
                Text(detail).font(.system(size: 11)).lineLimit(2).multilineTextAlignment(.center)
            }
        }
    }
}

private struct PlaybackButtonStyle: ButtonStyle {
    let prominent: Bool

    func makeBody(configuration: Configuration) -> some View {
        Control(configuration: configuration, prominent: prominent)
    }

    private struct Control: View {
        let configuration: ButtonStyleConfiguration
        let prominent: Bool
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @HoverState private var isHovered = false

        var body: some View {
            let highlighted = isEnabled && isHovered
            let background = (isEnabled && prominent ? 0.14 : 0) + (highlighted ? 0.11 : 0)
            let hoverScale = highlighted ? 1.08 : 1.0
            let pressScale = configuration.isPressed ? 0.92 : 1.0
            let scale = hoverScale * pressScale
            return configuration.label
                .frame(width: prominent ? 42 : 32, height: 32)
                .foregroundStyle(.white.opacity(isEnabled ? 1 : 0.35))
                .background(.white.opacity(background), in: Capsule())
                .scaleEffect(reduceMotion ? 1 : scale)
                .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.76), value: scale)
                .contentShape(Rectangle())
                .onHover { isHovered = $0 }
        }
    }
}
