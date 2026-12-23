import SwiftUI
import SwiftData

/// The ONE share flow for a finished workout — used by the post-workout celebration, the
/// Session summary in History and the reflection sheet. Same preview, same image, same
/// options everywhere: a style picker (story card / compact card) plus the muscle map.
struct SessionShareSheet: View {
    let session: TrainingSession
    var data: SessionSummaryData? = nil

    enum Style: String, CaseIterable, Identifiable {
        case story, card
        var id: String { rawValue }
        var title: String { self == .story ? Tr.t("Story") : Tr.t("Card") }
    }

    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var style: Style = .story
    @State private var images: [Style: UIImage] = [:]
    @State private var theme: ShareTheme? = nil
    @State private var themed: [ShareTheme: UIImage] = [:]
    @State private var themeContent: ShareContent? = nil
    @AppStorage("paya_share_tone") private var toneRaw: String = ShareTone.deadpan.rawValue
    @State private var tone: ShareTone = .deadpan

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    Picker("Style", selection: $style) {
                        ForEach(Style.allCases) { s in Text(verbatim: s.title).tag(s) }
                    }
                    .pickerStyle(.segmented)

                    HStack(spacing: 8) {
                        Button { shuffle() } label: {
                            Label("Surprise me", systemImage: "shuffle")
                                .font(.pulse(.caption))
                                .lineLimit(1)
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .background(Pulse.ai).foregroundColor(Pulse.onFill).clipShape(Capsule())

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
                        Spacer()
                        ForEach(ShareTone.allCases) { t in
                            Button { changeTone(t) } label: {
                                Text(t.title).font(.pulse(.caption))
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(tone == t ? Pulse.hydration : Pulse.surfaceFallback)
                                    .foregroundColor(tone == t ? .white : Pulse.textSecondary).clipShape(Capsule())

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
                        }
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(ShareTheme.allCases) { t in
                                Button {
                                    theme = (theme == t) ? nil : t
                                    renderTheme()
                                } label: {
                                    Text(t.title)
                                        .font(.pulse(.caption))
                                        .padding(.horizontal, 14).padding(.vertical, 8)
                                        .background(theme == t ? Pulse.hydration : Pulse.surfaceFallback)
                                        .foregroundColor(theme == t ? .white : Pulse.textSecondary)
                                        .clipShape(Capsule())

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
                            }
                        }
                    }

                    if let img = (theme.flatMap { themed[$0] }) ?? images[style] {
                        Image(uiImage: img)
                            .resizable().scaledToFit()
                            .frame(maxHeight: 540)
                            .clipShape(RoundedRectangle(cornerRadius: 22))
                            .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
                        ShareLink(
                            item: Image(uiImage: img),
                            preview: SharePreview(Tr.t("My Paya workout"), image: Image(uiImage: img))
                        ) {
                            Label("Share workout", systemImage: "square.and.arrow.up")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(Pulse.onFill)
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: 52)
                                .background(Pulse.hydration)
                                .clipShape(RoundedRectangle(cornerRadius: 18))
                        }
                        // Destinations row (S1): one tap to the places people actually post.
                        HStack(spacing: 10) {
                            if InstagramStories.canShare {
                                Button { InstagramStories.share(img, asSticker: false); Haptics.select() } label: {
                                    Label(Tr.t("Instagram Stories"), systemImage: "camera")
                                        .font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                                        .frame(maxWidth: .infinity, minHeight: 48)
                                        .background(Pulse.surfaceFallback).clipShape(RoundedRectangle(cornerRadius: 16))
                                }
                            }
                            Button { InstagramStories.copy(img); Haptics.success() } label: {
                                Label(Tr.t("Copy"), systemImage: "doc.on.doc")
                                    .font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                                    .frame(maxWidth: .infinity, minHeight: 48)
                                    .background(Pulse.surfaceFallback).clipShape(RoundedRectangle(cornerRadius: 16))
                            }
                        }
                    } else {
                        ProgressView().frame(height: 300)
                    }
                    ShareCardGallery(session: session, summary: data)
                    BodyHeatmapCard(session: session)
                }
                .padding(20)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle("Share workout")
            .navigationBarTitleDisplayMode(.inline)
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
        .task {
            tone = ShareTone(rawValue: toneRaw) ?? .deadpan
            render()
            shuffle()
        }
    }

    @MainActor
    private func buildContent() -> ShareContent {
        let d = data ?? SessionSummaryData.build(session: session, context: modelContext,
                                                 profile: appState.profile, includeNext: false)
        return ThemedShareRenderer.content(session: session, data: d, prefersLbs: appState.profile.prefersLbs,
                                           sexRaw: appState.profile.sexRaw, name: appState.profile.name,
                                           tone: tone, context: modelContext)
    }

    @MainActor
    private func renderTheme() {
        guard let t = theme else { return }
        if themed[t] == nil {
            if themeContent == nil { themeContent = buildContent() }
            if let c = themeContent { themed[t] = ThemedShareRenderer.image(theme: t, content: c) }
        }
    }

    @MainActor
    private func shuffle() {
        themeContent = buildContent()
        themed = [:]
        theme = ThemedShareRenderer.pick(for: themeContent!)
        renderTheme()
    }

    @MainActor
    private func changeTone(_ t: ShareTone) {
        tone = t
        toneRaw = t.rawValue
        themeContent = nil
        themed = [:]
        renderTheme()
    }

    @MainActor
    private func render() {
        guard images.isEmpty else { return }
        let d = data ?? SessionSummaryData.build(session: session, context: modelContext,
                                                 profile: appState.profile, includeNext: false)
        let lbs = appState.profile.prefersLbs
        images[.story] = WorkoutShareRenderer.image(for: session, data: d, prefersLbs: lbs, accent: Pulse.hydration)
        images[.card] = SessionShareRenderer.render(
            session: session, data: d, prefersLbs: lbs, profileName: appState.profile.name,
            profileColor: SessionType(rawValue: session.sessionType)?.color ?? Pulse.hydration)
    }
}
