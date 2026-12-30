import SwiftUI
import Combine
import MediaPlayer

/// Backlog W8 A (Emin, 24 Dec): a mini player on the live workout screen for the Music app
/// (play / pause, next, what's playing). It controls Apple Music only; other apps keep their own controls.
/// Asks for Apple Music access the first time you tap it, and hides itself if you say no.
struct WorkoutMusicBar: View {
    @State private var status: MPMediaLibraryAuthorizationStatus = .notDetermined
    @State private var title: String?
    @State private var artist: String?
    @State private var art: UIImage?
    @State private var playing = false

    private nonisolated static var sys: MPMusicPlayerController { .systemMusicPlayer }
    private var player: MPMusicPlayerController { Self.sys }

    /// Every call into the Music player is a blocking cross-process request. If the Music app is
    /// stuck, doing it on the main thread froze the whole app (and the Məşq tab on every reopen).
    /// So all player work runs on a background queue and only the result comes back to the screen.
    private nonisolated static let queue = DispatchQueue(label: "paya.music", qos: .utility)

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
                Button { let wasPlaying = playing; playing.toggle(); tap { wasPlaying ? Self.sys.pause() : Self.sys.play() } } label: {
                    Image(systemName: playing ? "pause.fill" : "play.fill").font(.system(size: 18, weight: .bold))
                        .foregroundColor(Pulse.textPrimary).frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(playing ? NCopy.t("Pause", "Dayandır") : NCopy.t("Play", "Səsləndir")))
                Button { tap { Self.sys.skipToNextItem() } } label: {
                    Image(systemName: "forward.fill").font(.system(size: 16, weight: .bold))
                        .foregroundColor(Pulse.textPrimary).frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(NCopy.t("Next song", "Növbəti mahnı")))
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 18).fill(Pulse.surfaceFallback))
            .task {
                // Reading the permission can also wait on the Music service: do it off the main thread.
                let s = await Task.detached { MPMediaLibrary.authorizationStatus() }.value
                status = s
                guard s == .authorized else { return }
                Self.queue.async { Self.sys.beginGeneratingPlaybackNotifications() }
                refresh()
            }
            .onReceive(NotificationCenter.default.publisher(for: .MPMusicPlayerControllerNowPlayingItemDidChange).receive(on: DispatchQueue.main)) { _ in refresh() }
            .onReceive(NotificationCenter.default.publisher(for: .MPMusicPlayerControllerPlaybackStateDidChange).receive(on: DispatchQueue.main)) { _ in refresh() }
        }
    }

    /// Runs `action` once Apple Music access is granted (asks the first time).
    private func tap(_ action: @escaping () -> Void) {
        Haptics.light()
        if status == .authorized {
            Self.queue.async { action() }
            refresh(after: 0.4)
            return
        }
        MPMediaLibrary.requestAuthorization { s in
            Task { @MainActor in
                status = s
                guard s == .authorized else { return }
                Self.queue.async { Self.sys.beginGeneratingPlaybackNotifications(); action() }
                refresh(after: 0.4)
            }
        }
    }

    private func refresh(after delay: Double = 0) {
        guard status == .authorized else { return }
        Self.queue.asyncAfter(deadline: .now() + delay) {
            let p = Self.sys   // the first touch of the player is the slow one: keep it off the main thread
            let item = p.nowPlayingItem
            let t = item?.title, a = item?.artist
            let image = item?.artwork?.image(at: CGSize(width: 88, height: 88))
            let isPlaying = p.playbackState == .playing
            DispatchQueue.main.async {
                title = t; artist = a; art = image; playing = isPlaying
            }
        }
    }
}
