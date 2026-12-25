import SwiftUI
import Combine
import MediaPlayer

/// Backlog W8 A (Emin, 24 Dec): a mini player on the live workout screen for the Music app
/// (play / pause, next, what's playing). It controls Apple Music only; other apps keep their own controls.
/// Asks for Apple Music access the first time you tap it, and hides itself if you say no.
struct WorkoutMusicBar: View {
    @State private var status = MPMediaLibrary.authorizationStatus()
    @State private var title: String?
    @State private var artist: String?
    @State private var art: UIImage?
    @State private var playing = false

    private var player: MPMusicPlayerController { .systemMusicPlayer }

    var body: some View {
        if status == .authorized || status == .notDetermined {
            HStack(spacing: 12) {
                Group {
                    if let art { Image(uiImage: art).resizable().scaledToFill() }
                    else { Image(systemName: "music.note").font(.system(size: 18, weight: .bold)).foregroundColor(Pulse.onFill) }
                }
                .frame(width: 44, height: 44)
                .background(Pulse.ink.opacity(0.85))
                .clipShape(RoundedRectangle(cornerRadius: 10))

                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title ?? NCopy.t("Music", "Musiqi"))
                        .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                    Text(verbatim: artist ?? "Apple Music")
                        .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                Button { tap { playing ? player.pause() : player.play() } } label: {
                    Image(systemName: playing ? "pause.fill" : "play.fill").font(.system(size: 18, weight: .bold))
                        .foregroundColor(Pulse.textPrimary).frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(playing ? NCopy.t("Pause", "Dayandır") : NCopy.t("Play", "Oynat")))
                Button { tap { player.skipToNextItem() } } label: {
                    Image(systemName: "forward.fill").font(.system(size: 16, weight: .bold))
                        .foregroundColor(Pulse.textPrimary).frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(NCopy.t("Next song", "Növbəti mahnı")))
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 18).fill(Pulse.surfaceFallback))
            .onAppear {
                guard status == .authorized else { return }
                player.beginGeneratingPlaybackNotifications()
                refresh()
            }
            .onReceive(NotificationCenter.default.publisher(for: .MPMusicPlayerControllerNowPlayingItemDidChange).receive(on: DispatchQueue.main)) { _ in refresh() }
            .onReceive(NotificationCenter.default.publisher(for: .MPMusicPlayerControllerPlaybackStateDidChange).receive(on: DispatchQueue.main)) { _ in refresh() }
        }
    }

    /// Runs `action` once Apple Music access is granted (asks the first time).
    private func tap(_ action: @escaping () -> Void) {
        Haptics.light()
        if status == .authorized { action(); refresh(); return }
        MPMediaLibrary.requestAuthorization { s in
            Task { @MainActor in
                status = s
                guard s == .authorized else { return }
                player.beginGeneratingPlaybackNotifications()
                action()
                refresh()
            }
        }
    }

    private func refresh() {
        guard status == .authorized else { return }
        let item = player.nowPlayingItem
        title = item?.title
        artist = item?.artist
        art = item?.artwork?.image(at: CGSize(width: 88, height: 88))
        playing = player.playbackState == .playing
    }
}
