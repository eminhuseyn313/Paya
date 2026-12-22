import SwiftUI
import SwiftData
import PhotosUI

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

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("More cards").font(.pulse(.headline))
            if data == nil {
                ProgressView().frame(maxWidth: .infinity, minHeight: 80)
            } else if specs.isEmpty {
                Text("Cards appear here when Paya has the numbers for them.").font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(specs) { s in
                            Button { selected = s.id; photo = nil; photoItem = nil; render() } label: {
                                Text(s.name).font(.pulse(.caption)).padding(.horizontal, 14).frame(minHeight: 44)
                                    .background(selected == s.id ? Pulse.hydration : Pulse.surfaceFallback)
                                    .foregroundColor(selected == s.id ? .white : Pulse.textSecondary).clipShape(Capsule())
                            }
                        }
                    }
                }
                Button {
                    guard !specs.isEmpty else { return }
                    selected = specs.randomElement()?.id ?? selected
                    style = ShareCardStyle.allCases.randomElement() ?? style
                    Haptics.select()
                    render()
                } label: {
                    Label("Surprise me", systemImage: "dice").font(.pulse(.caption)).foregroundColor(Pulse.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 44).background(Pulse.surfaceFallback).clipShape(RoundedRectangle(cornerRadius: 12))
                }
                Picker(Tr.t("Style"), selection: $style) { ForEach(ShareCardStyle.allCases) { Text(verbatim: $0 == .a ? Tr.t("Dark") : Tr.t("Light")).tag($0) } }
                    .pickerStyle(.segmented).onChange(of: style) { _, _ in render() }
                HStack {
                    Toggle("Hide numbers", isOn: $hide).onChange(of: hide) { _, _ in render() }
                    Picker("", selection: $feed) { Text("Story").tag(false); Text("Feed").tag(true) }
                        .pickerStyle(.segmented).frame(width: 130).onChange(of: feed) { _, _ in render() }
                }.font(.pulse(.caption))
                if spec?.usesPhoto == true {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label(photo == nil ? "Add your photo" : "Change photo", systemImage: "photo").font(.pulse(.caption))
                            .frame(maxWidth: .infinity, minHeight: 44).background(Pulse.surfaceFallback).clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .onChange(of: photoItem) { _, item in
                        Task {
                            if let d = try? await item?.loadTransferable(type: Data.self), let img = UIImage(data: d) { photo = img; render() }
                        }
                    }
                }
                if let image {
                    Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 460)
                        .clipShape(RoundedRectangle(cornerRadius: 18)).shadow(color: .black.opacity(0.35), radius: 16, y: 8)
                        .frame(maxWidth: .infinity)
                    ShareLink(item: ShareCardPNG(image: image), preview: SharePreview(Tr.t("My Paya card"), image: Image(uiImage: image))) {
                        Label("Share card", systemImage: "square.and.arrow.up").font(.subheadline.weight(.semibold)).foregroundColor(Pulse.onFill)
                            .frame(maxWidth: .infinity, minHeight: 48).background(Pulse.hydration).clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    HStack(spacing: 10) {
                        if InstagramStories.canShare {
                            Button { InstagramStories.share(image, asSticker: false) } label: { smallLabel("Instagram Stories", "camera") }
                        }
                        Button { InstagramStories.copy(image) } label: { smallLabel("Copy", "doc.on.doc") }
                    }
                }
            }
        }
        .task { await load() }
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
        .preferredColorScheme(.dark)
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
