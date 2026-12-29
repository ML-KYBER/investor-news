import AVFoundation
import AVKit
import MediaPlayer
import SwiftUI

enum NowPlaying {
    private static var current: AVPlayer?
    private static var isRegistered = false
    private static var artworkTask: Task<Void, Never>?

    static func activate() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback)
        try? session.setActive(true)
    }

    static func set(player: AVPlayer, title: String, subtitle: String?, isLive: Bool, artworkURL: URL? = nil, artwork: UIImage? = nil) {
        activate()
        player.audiovisualBackgroundPlaybackPolicy = .continuesIfPossible
        current = player
        register()
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: title,
            MPNowPlayingInfoPropertyIsLiveStream: isLive,
            MPNowPlayingInfoPropertyPlaybackRate: Double(player.rate),
        ]
        if let subtitle {
            info[MPMediaItemPropertyArtist] = subtitle
        }
        let artwork = artwork ?? SampleImage.name(in: artworkURL).flatMap { UIImage(named: $0) }
        if let artwork {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: artwork.size) { _ in artwork }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        artworkTask?.cancel()
        if let artworkURL, artwork == nil {
            artworkTask = Task {
                guard let (data, _) = try? await URLSession.shared.data(from: artworkURL), let image = UIImage(data: data), !Task.isCancelled, current === player else { return }
                update { $0[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image } }
            }
        }
        refresh()
    }

    static func refresh() {
        guard let player = current else { return }
        update { info in
            info[MPNowPlayingInfoPropertyPlaybackRate] = Double(player.rate)
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = player.currentTime().seconds.isFinite ? player.currentTime().seconds : 0
            if let duration = player.currentItem?.duration.seconds, duration.isFinite, duration > 0 {
                info[MPMediaItemPropertyPlaybackDuration] = duration
            }
        }
    }

    static func clear(_ player: AVPlayer? = nil) {
        if let player, current !== player { return }
        artworkTask?.cancel()
        let wasPlaying = current != nil
        current = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        guard wasPlaying else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard current == nil else { return }
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    private static func update(_ change: (inout [String: Any]) -> Void) {
        var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
        change(&info)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private static func register() {
        guard !isRegistered else { return }
        isRegistered = true
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { _ in
            MainActor.assumeIsolated {
                current?.play()
                refresh()
            }
            return .success
        }
        center.pauseCommand.addTarget { _ in
            MainActor.assumeIsolated {
                current?.pause()
                refresh()
            }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { _ in
            MainActor.assumeIsolated {
                guard let player = current else { return }
                if player.rate == 0 {
                    player.play()
                } else {
                    player.pause()
                }
                refresh()
            }
            return .success
        }
        center.skipForwardCommand.preferredIntervals = [15]
        center.skipForwardCommand.addTarget { event in
            MainActor.assumeIsolated {
                skip(by: (event as? MPSkipIntervalCommandEvent)?.interval ?? 15)
            }
            return .success
        }
        center.skipBackwardCommand.preferredIntervals = [15]
        center.skipBackwardCommand.addTarget { event in
            MainActor.assumeIsolated {
                skip(by: -((event as? MPSkipIntervalCommandEvent)?.interval ?? 15))
            }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { event in
            MainActor.assumeIsolated {
                guard let player = current, let position = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime else { return }
                player.seek(to: CMTime(seconds: position, preferredTimescale: 600))
                refresh()
            }
            return .success
        }
    }

    private static func skip(by seconds: Double) {
        guard let player = current, player.currentItem?.duration.seconds.isFinite == true else { return }
        let target = max(0, player.currentTime().seconds + seconds)
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600))
        refresh()
    }
}

struct RoutePicker: UIViewRepresentable {
    var tint = UIColor.white

    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = tint
        view.activeTintColor = tint
        view.prioritizesVideoDevices = true
        return view
    }

    func updateUIView(_ view: AVRoutePickerView, context: Context) {}
}
