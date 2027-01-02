import SwiftUI
import SwiftData

/// The ONE share flow for a finished workout — used by the post-workout celebration, the
/// Session summary in History and the reflection sheet. Same preview, same image, same
/// options everywhere.
///
/// S1 · Tam ekran: one big card you swipe sideways through every design (the classic Paya card
/// in story or compact-card format, then every themed poster), "n / total", shuffle (never repeats
/// a poster from the last 6 shares), grid of all designs; one options row (format + tone);
/// destinations row. Below: the other share cards and the muscle map.
struct SessionShareSheet: View {
    let session: TrainingSession
    var data: SessionSummaryData? = nil

    enum Style: String, CaseIterable, Identifiable {
        case story, card
        var id: String { rawValue }
        var title: String { self == .story ? Tr.t("Story") : DeepL10n.t("Square", az: "Kvadrat", tr: "Kare", ru: "Квадрат") }   // not "Card": a poster is called that (Emin, Dec 23)
    }

    /// One swipe page: the classic Paya card (story or card format) or one themed poster.
    enum Page: Hashable, Identifiable {
        case classic
        case theme(ShareTheme)
        var id: String {
            switch self {
            case .classic: return "classic"
            case .theme(let t): return t.rawValue
            }
        }
        var title: String {
            switch self {
            case .classic: return Tr.t("Classic")
            case .theme(let t): return t.title
            }
        }
        static var all: [Page] { [Page.classic] + ShareTheme.allCases.map { Page.theme($0) } }
    }

    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var style: Style = .story
    @State private var images: [Style: UIImage] = [:]
    @State private var page: Page = .classic
    @State private var themed: [ShareTheme: UIImage] = [:]
    @State private var themeContent: ShareContent? = nil
    @AppStorage("paya_share_tone") private var toneRaw: String = ShareTone.deadpan.rawValue
    @State private var tone: ShareTone = .deadpan
    @State private var showGrid = false

    private let pages: [Page] = Page.all
    private var position: Int { (pages.firstIndex(of: page) ?? 0) + 1 }
    private var currentImage: UIImage? { image(for: page) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    topRow
                    TabView(selection: $page) {
                        ForEach(pages) { p in
                            cardPage(p).tag(p)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .frame(height: 500)
                    .onChange(of: page) { _, newPage in
                        HealthMonitor.note("share page \(newPage.id)")
                        render(newPage)
                        trimImages()
                    }

                    Text(verbatim: page.title)
                        .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        .lineLimit(1).frame(maxWidth: .infinity)
                    optionsRow
                    destinationsRow
                    ShareCardGallery(session: session, summary: data)
                    BodyHeatmapCard(session: session)
                }
                .padding(20)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(Tr.t("Share workout"))
            .navigationBarTitleDisplayMode(.inline)
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } }
            }
            .sheet(isPresented: $showGrid) { gridSheet }
        }
        .environment(\.colorScheme, .dark)   // Dec 27: poster sheet stays dark, but no longer flips the rest of the app (was preferredColorScheme)
        .task {
            tone = ShareTone(rawValue: toneRaw) ?? .deadpan
            render()
            shuffle()
        }
    }

    // MARK: - S1 pieces

    /// "n / total" · shuffle (Surprise me) · grid of all designs.
    private var topRow: some View {
        HStack(spacing: 8) {
            Text(verbatim: "\(position) / \(pages.count)").font(.pulse(size: 15, weight: .bold)).monospacedDigit()
                .foregroundColor(Pulse.textPrimary)
            Spacer()
            Button { shuffle(); Haptics.select() } label: {
                Image(systemName: "dice").font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    .frame(width: 44, height: 44).background(Circle().fill(Color.white.opacity(0.08)))
            }
            .accessibilityLabel(Text(Tr.t("Surprise me")))
            Button { showGrid = true } label: {
                Image(systemName: "square.grid.3x3").font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    .frame(width: 44, height: 44).background(Circle().fill(Color.white.opacity(0.08)))
            }
            .accessibilityLabel(Text(Tr.t("All cards")))
        }
    }

    /// One page: the rendered design as big as the space allows. Side pages are dimmed while swiping.
    @ViewBuilder
    private func cardPage(_ p: Page) -> some View {
        Group {
            if let img = image(for: p) {
                Image(uiImage: img).resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 22))
                    .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
            } else {
                RoundedRectangle(cornerRadius: 22).fill(Pulse.surfaceFallback)
                    .overlay(ProgressView())
                    .aspectRatio(0.5625, contentMode: .fit)
                    .onAppear {
                        // Only the page you are on and its two neighbours are drawn. Drawing every page the
                        // pager touches filled memory with 1080x1920 pictures and the app was closed.
                        guard isNear(p) else { return }
                        DispatchQueue.main.async { render(p); trimImages() }
                    }
            }
        }
        .opacity(p == page ? 1 : 0.5)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Hekayə / Kart (classic card format) · Quru / Coşqun / Yumşaq (poster tone), in one row.
    private var optionsRow: some View {
        HStack(spacing: 8) {
            Picker(Tr.t("Style"), selection: $style) {
                ForEach(Style.allCases) { s in Text(verbatim: s.title).tag(s) }
            }
            .pickerStyle(.segmented).frame(maxWidth: 140)
            .onChange(of: style) { _, _ in
                // The format belongs to the classic card: bring it into view so the change shows.
                if page != .classic { page = .classic }
                render()
            }
            Picker(Tr.t("Tone"), selection: toneBinding) {
                ForEach(ShareTone.allCases) { t in Text(verbatim: t.title).tag(t) }
            }
            .pickerStyle(.segmented)
        }
    }

    private var toneBinding: Binding<ShareTone> {
        Binding(get: { tone }, set: { changeTone($0) })
    }

    /// Instagram Hekayə · Kopyala · Paylaş (system sheet: WhatsApp, Save Image and the rest).
    @ViewBuilder
    private var destinationsRow: some View {
        if let img = currentImage {
            HStack(spacing: 8) {
                if InstagramStories.canShare {
                    Button { InstagramStories.share(img, asSticker: false); Haptics.select() } label: {
                        destination("camera.circle.fill", Tr.t("Instagram Story"))
                    }
                }
                Button { InstagramStories.copy(img); Haptics.success() } label: {
                    destination("doc.on.doc", Tr.t("Copy"))
                }
                ShareLink(item: ShareCardPNG(image: img),
                          preview: SharePreview(Tr.t("My Paya workout"), image: Image(uiImage: img))) {
                    destination("square.and.arrow.up", Tr.t("Share"), hero: true)
                }
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, minHeight: 60)
        }
    }

    private func destination(_ icon: String, _ title: String, hero: Bool = false) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).font(.pulse(size: 20, weight: .semibold))
            Text(verbatim: title).font(.pulse(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundColor(hero ? Pulse.onFill : Pulse.textPrimary)
        .frame(maxWidth: .infinity, minHeight: 60)
        .background(RoundedRectangle(cornerRadius: 16).fill(hero ? Pulse.hydration : Pulse.surfaceFallback))
    }

    /// Every design in a 3-column grid; tap one to go back to it as the big card.
    private var gridSheet: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: HomeSpace.gridGap), count: 3), spacing: 12) {
                    ForEach(pages) { p in
                        Button { page = p; showGrid = false; render(p); trimImages() } label: {
                            VStack(spacing: 4) {
                                Group {
                                    if let img = image(for: p) {
                                        Image(uiImage: img).resizable().scaledToFit()
                                            .accessibilityIdentifier("share.thumb.ready")   // Jan 2: UI test id only
                                    } else {
                                        RoundedRectangle(cornerRadius: 10).fill(Pulse.surfaceFallback)
                                            .aspectRatio(0.5625, contentMode: .fit)
                                            .overlay(Image(systemName: "photo").foregroundColor(Pulse.textTertiary))
                                            .accessibilityElement()
                                            .accessibilityIdentifier("share.thumb.empty")   // Jan 2: UI test id only
                                    }
                                }
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(p == page ? Pulse.hydration : .clear, lineWidth: 2))
                                Text(verbatim: p.title).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(Tr.t("All cards"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { showGrid = false } } }
        }
        .environment(\.colorScheme, .dark)   // Dec 27: poster sheet stays dark, but no longer flips the rest of the app (was preferredColorScheme)
    }

    // MARK: - Rendering

    private func isNear(_ p: Page) -> Bool {
        guard let a = pages.firstIndex(of: p), let b = pages.firstIndex(of: page) else { return false }
        return abs(a - b) <= 1
    }

    /// Keep only the current page and its neighbours in memory (each picture is about 8 MB).
    @MainActor
    private func trimImages() {
        let keep = Set(pages.filter { isNear($0) }.compactMap { p -> ShareTheme? in
            if case .theme(let t) = p { return t } else { return nil }
        })
        if themed.keys.contains(where: { !keep.contains($0) }) {
            themed = themed.filter { keep.contains($0.key) }
        }
    }

    private func image(for p: Page) -> UIImage? {
        switch p {
        case .classic: return images[style]
        case .theme(let t): return themed[t]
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
    private func render(_ p: Page) {
        switch p {
        case .classic: render()
        case .theme(let t): renderTheme(t)
        }
    }

    @MainActor
    private func renderTheme(_ t: ShareTheme) {
        if themed[t] == nil {
            if themeContent == nil { themeContent = buildContent() }
            if let c = themeContent { themed[t] = ThemedShareRenderer.image(theme: t, content: c) }
        }
    }

    /// Surprise me: a trigger-matched poster, never one used in the last 6 shares (see ThemedShareRenderer.pick).
    @MainActor
    private func shuffle() {
        let c = buildContent()
        themeContent = c
        themed = [:]
        let t = ThemedShareRenderer.pick(for: c)
        page = .theme(t)
        renderTheme(t)
    }

    @MainActor
    private func changeTone(_ t: ShareTone) {
        tone = t
        toneRaw = t.rawValue
        themeContent = nil
        themed = [:]
        render(page)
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
