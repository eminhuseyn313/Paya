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
        var title: String { self == .story ? "Story" : "Card" }
    }

    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var style: Style = .story
    @State private var images: [Style: UIImage] = [:]
    @State private var theme: ShareTheme? = nil
    @State private var themed: [ShareTheme: UIImage] = [:]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    Picker("Style", selection: $style) {
                        ForEach(Style.allCases) { s in Text(LocalizedStringKey(s.title)).tag(s) }
                    }
                    .pickerStyle(.segmented)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(ShareTheme.allCases) { t in
                                Button {
                                    theme = (theme == t) ? nil : t
                                    renderTheme()
                                } label: {
                                    Text(t.title)
                                        .font(.footnote.weight(.semibold))
                                        .padding(.horizontal, 14).padding(.vertical, 8)
                                        .background(theme == t ? Pulse.hydration : Pulse.surfaceFallback)
                                        .foregroundColor(theme == t ? .white : Pulse.textSecondary)
                                        .clipShape(Capsule())
                                }
                            }
                        }
                    }

                    if let img = (theme.flatMap { themed[$0] }) ?? images[style] {
                        Image(uiImage: img)
                            .resizable().scaledToFit()
                            .frame(maxHeight: 460)
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                            .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
                        ShareLink(
                            item: Image(uiImage: img),
                            preview: SharePreview(Tr.t("My Paya workout"), image: Image(uiImage: img))
                        ) {
                            Label("Share workout", systemImage: "square.and.arrow.up")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(Pulse.hydration)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                    } else {
                        ProgressView().frame(height: 300)
                    }
                    BodyHeatmapCard(session: session)
                }
                .padding(20)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle("Share workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
        .task { render() }
    }

    @MainActor
    private func renderTheme() {
        guard let t = theme, themed[t] == nil else { return }
        let d = data ?? SessionSummaryData.build(session: session, context: modelContext,
                                                 profile: appState.profile, includeNext: false)
        themed[t] = ThemedShareRenderer.image(theme: t, session: session, data: d,
                                              prefersLbs: appState.profile.prefersLbs,
                                              sexRaw: appState.profile.sexRaw)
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
