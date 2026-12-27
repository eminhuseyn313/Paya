import SwiftUI
import SwiftData
import PhotosUI
import ImageIO

/// Decodes a picked photo at most `maxPixel` wide/high (a 12 MP photo kept in memory for the poster is wasteful).
nonisolated enum SharePhotoDownsampler {
    static func image(from data: Data, maxPixel: CGFloat = 1600) -> UIImage? {
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ]
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return UIImage(data: data) }
        return UIImage(cgImage: cg)
    }
}

/// All the extra share cards in one place. Only cards Paya has real data for are shown.
struct ShareCardGallery: View {
    var session: TrainingSession? = nil
    var summary: SessionSummaryData? = nil

    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var data: ShareCardData?
    @State private var specs: [ShareCardSpec] = []
    @State private var selected: String = ""
    @State private var style: ShareCardStyle = .a
    @State private var hide = false
    @State private var feed = false
    @State private var photoItem: PhotosPickerItem?
    @State private var photo: UIImage?
    @State private var image: UIImage?
    @State private var igSent = false

    private var spec: ShareCardSpec? { specs.first { $0.id == selected } }

    // S1 · Tam ekran: one big swipeable card, "n / total", shuffle, grid; one options row; destinations row.
    @State private var cache: [String: UIImage] = [:]
    @State private var showGrid = false
    // Backlog S4: card 10 as a video
    @State private var videoURL: URL?
    @State private var makingVideo = false

    var body: some View {
        VStack(spacing: 12) {
            if data == nil {
                ProgressView().frame(maxWidth: .infinity, minHeight: 80)
            } else if specs.isEmpty {
                Text("Cards appear here when Paya has the numbers for them.").font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
            } else {
                topRow
                TabView(selection: $selected) {
                    ForEach(specs) { s in
                        cardPage(s).tag(s.id)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(height: feed ? 340 : 430)
                .onChange(of: selected) { _, _ in photo = nil; photoItem = nil; render() }

                if let spec {
                    Text(verbatim: spec.name).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        .lineLimit(1).frame(maxWidth: .infinity)
                }
                optionsRow
                destinationsRow
            }
        }
        .task { await load() }
        .sheet(isPresented: $showGrid) { gridSheet }
    }

    private var position: Int { (specs.firstIndex { $0.id == selected } ?? 0) + 1 }

    private var topRow: some View {
        HStack(spacing: 8) {
            Text(verbatim: "\(position) / \(specs.count)").font(.pulse(size: 15, weight: .bold)).monospacedDigit()
                .foregroundColor(Pulse.textPrimary)
            Spacer()
            Button {
                selected = specs.randomElement()?.id ?? selected
                style = ShareCardStyle.allCases.randomElement() ?? style
                cache = [:]
                Haptics.select()
                render()
            } label: {
                Image(systemName: "dice").font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    .frame(width: 44, height: 44).background(Circle().fill(Color.white.opacity(0.08)))
            }
            .accessibilityLabel(Text("Surprise me"))
            if specs.count > 4 {
                Button { showGrid = true } label: {
                    Image(systemName: "square.grid.3x3").font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        .frame(width: 44, height: 44).background(Circle().fill(Color.white.opacity(0.08)))
                }
                .accessibilityLabel(Text(Tr.t("All cards")))
            }
        }
    }

    /// One page: the rendered card as big as the space allows. Only the centre card is fully opaque.
    @ViewBuilder
    private func cardPage(_ s: ShareCardSpec) -> some View {
        Group {
            if let img = (s.id == selected ? image : nil) ?? cache[s.id] {
                Image(uiImage: img).resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
            } else {
                RoundedRectangle(cornerRadius: 18).fill(Pulse.surfaceFallback)
                    .overlay(ProgressView())
                    .aspectRatio(feed ? 0.8 : 0.5625, contentMode: .fit)
                    .onAppear { renderThumb(s) }
            }
        }
        .opacity(s.id == selected ? 1 : 0.5)
        .padding(.horizontal, 24)
    }

    /// Tünd / Açıq · Hekayə / Lent · Rəqəmləri gizlət · Şəklini əlavə et, in one row.
    private var optionsRow: some View {
        HStack(spacing: 8) {
            Picker(Tr.t("Style"), selection: $style) { ForEach(ShareCardStyle.allCases) { Text(verbatim: $0 == .a ? Tr.t("Dark") : Tr.t("Light theme")).tag($0) } }
                .pickerStyle(.segmented).frame(maxWidth: 130)
                .onChange(of: style) { _, _ in cache = [:]; render() }
            Picker("", selection: $feed) { Text("Story").tag(false); Text("Feed").tag(true) }
                .pickerStyle(.segmented).frame(maxWidth: 130)
                .onChange(of: feed) { _, _ in cache = [:]; render() }
            Button { hide.toggle(); cache = [:]; render() } label: {
                Image(systemName: hide ? "eye.slash.fill" : "eye").font(.pulse(size: 16, weight: .semibold))
                    .foregroundColor(hide ? Pulse.hydration : Pulse.textPrimary)
                    .frame(width: 44, height: 44).background(Circle().fill(Color.white.opacity(0.08)))
            }
            .accessibilityLabel(Text("Hide numbers"))
            if spec?.usesPhoto == true {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Image(systemName: photo == nil ? "camera" : "camera.fill").font(.pulse(size: 16, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                        .frame(width: 44, height: 44).background(Circle().fill(Color.white.opacity(0.08)))
                }
                .accessibilityLabel(Text("Add your photo"))
                .onChange(of: photoItem) { _, item in
                    Task {
                        if let d = try? await item?.loadTransferable(type: Data.self),
                           let img = await Task.detached(priority: .userInitiated, operation: { SharePhotoDownsampler.image(from: d) }).value {
                            photo = img; render()
                        }
                    }
                }
            }
        }
    }

    /// Instagram Hekayə · Kopyala · Paylaş (system sheet: WhatsApp, Saxla and the rest).
    @ViewBuilder
    private var destinationsRow: some View {
        if let image {
            HStack(spacing: 8) {
                if InstagramStories.canShare {
                    Button { InstagramStories.share(image, asSticker: false) } label: { destination("camera.circle.fill", Tr.t("Instagram Story")) }
                }
                Button { InstagramStories.copy(image); Haptics.success() } label: { destination("doc.on.doc", Tr.t("Copy")) }
                ShareLink(item: ShareCardPNG(image: image), preview: SharePreview(Tr.t("My Paya card"), image: Image(uiImage: image))) {
                    destination("square.and.arrow.up", Tr.t("Share"))
                }
                if selected == "10", let s = spec, let d = data {
                    Button {
                        guard !makingVideo else { return }
                        makingVideo = true
                        Task {
                            var dd = d; dd.hideNumbers = hide
                            videoURL = await ShareCardVideo.make(spec: s, style: style, data: dd)
                            makingVideo = false
                            if videoURL != nil { Haptics.success() }
                        }
                    } label: {
                        destination(makingVideo ? "hourglass" : "play.rectangle.fill", makingVideo ? NCopy.t("Making…", "Hazırlanır…") : NCopy.t("Video", "Video"))
                    }
                    .disabled(makingVideo)
                }
            }
            .sheet(isPresented: Binding(get: { videoURL != nil }, set: { if !$0 { videoURL = nil } })) {
                if let u = videoURL { ShareVideoSheet(url: u) }
            }
        }
    }

    private func destination(_ icon: String, _ title: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).font(.pulse(size: 20, weight: .semibold))
            Text(verbatim: title).font(.pulse(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundColor(Pulse.textPrimary)
        .frame(maxWidth: .infinity, minHeight: 60)
        .background(RoundedRectangle(cornerRadius: 16).fill(Pulse.surfaceFallback))
    }

    /// All cards in a 3-column grid; tap one to go back to it as the big card.
    private var gridSheet: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 12) {
                    ForEach(specs) { s in
                        Button { selected = s.id; showGrid = false } label: {
                            VStack(spacing: 4) {
                                Group {
                                    if let img = cache[s.id] {
                                        Image(uiImage: img).resizable().scaledToFit()
                                    } else {
                                        RoundedRectangle(cornerRadius: 10).fill(Pulse.surfaceFallback)
                                            .aspectRatio(0.5625, contentMode: .fit)
                                            .onAppear { renderThumb(s) }
                                    }
                                }
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(s.id == selected ? Pulse.hydration : .clear, lineWidth: 2))
                                Text(verbatim: s.name).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1)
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
    }

    @MainActor private func renderThumb(_ s: ShareCardSpec) {
        guard cache[s.id] == nil, var d = data else { return }
        d.hideNumbers = hide
        cache[s.id] = ShareCardRenderer.image(spec: s, style: style, data: d, photo: nil, feed: feed)
    }

    private func smallLabel(_ t: LocalizedStringKey, _ icon: String) -> some View {
        Label(t, systemImage: icon).font(.pulse(.caption)).frame(maxWidth: .infinity, minHeight: 44)
            .background(Pulse.surfaceFallback).foregroundColor(Pulse.textPrimary).clipShape(RoundedRectangle(cornerRadius: 12))
    }

    @MainActor private func load() async {
        guard data == nil else { return }
        let d0: SessionSummaryData? = session.map { summary ?? SessionSummaryData.build(session: $0, context: modelContext, profile: appState.profile, includeNext: false) }
        let store = BiometricStore.shared
        if store.history.isEmpty { await store.loadHistory(daysBack: 30) }
        let ready = ReadinessEngine.compute(store: store, context: modelContext)?.score
        let built = await ShareCardDataBuilder.build(session: session, data: d0, context: modelContext,
                                                     prefersLbs: appState.profile.prefersLbs, name: appState.profile.name, readiness: ready)
        let checked = ShareCardQA.clean(built)
        data = checked.data
        specs = ShareCardRegistry.available(for: checked.data)
        selected = specs.first?.id ?? ""
        render()
    }

    @MainActor private func render() {
        guard var d = data, let s = spec else { image = nil; return }
        d.hideNumbers = hide
        image = ShareCardRenderer.image(spec: s, style: style, data: d, photo: photo, feed: feed)
    }
}


/// Share cards that are NOT about one workout: sleep, food, steps, week, health. Reached from
/// the Health, Nutrition and Progress tabs, so sharing never needs a workout first.
struct ShareCardsSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                ShareCardGallery().padding(20)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle("Share cards")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } } }
        }
        .environment(\.colorScheme, .dark)   // Dec 27: poster sheet stays dark, but no longer flips the rest of the app (was preferredColorScheme)
    }
}

/// A calm, full-width row that opens the share cards. Drop it anywhere.
struct ShareCardsRow: View {
    @State private var show = false
    var body: some View {
        Button { show = true; Haptics.select() } label: {
            HStack(spacing: 10) {
                Image(systemName: "square.and.arrow.up").font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.hydration).frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Share cards").font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    Text("Sleep, steps, food, your week and more").font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textSecondary)
            }
            .padding(14).frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .background(Pulse.surfaceFallback, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $show) { ShareCardsSheet() }
    }
}
