import SwiftUI
import SwiftData

// MARK: - Share report (Progress screen, More menu)
//
// Pick a range, see the pages, share the PDF. One hero action: Share report.

struct ProgressReportView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @State private var range: ProgressReportRange = .w12
    @State private var isLoading = false
    @State private var pageImages: [UIImage] = []
    @State private var pdfURL: URL?

    var body: some View {
        NavigationStack {
            ZStack {
                Pulse.canvasFallback.ignoresSafeArea()
                VStack(spacing: 12) {
                    Picker(Tr.t("Range"), selection: $range) {
                        ForEach(ProgressReportRange.allCases) { r in
                            Text(r.label).tag(r)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                    ScrollView {
                        VStack(spacing: 14) {
                            if isLoading && pageImages.isEmpty {
                                ProgressView()
                                    .tint(Pulse.textPrimary)
                                    .padding(.top, 60)
                                Text(Tr.t("Building your report..."))
                                    .font(.pulse(size: 15, weight: .medium))
                                    .foregroundColor(Pulse.textSecondary)
                            }
                            ForEach(Array(pageImages.enumerated()), id: \.offset) { _, image in
                                Image(uiImage: image)
                                    .resizable()
                                    .scaledToFit()
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                                    .shadow(color: .black.opacity(0.4), radius: 8, y: 3)
                                    .opacity(isLoading ? 0.5 : 1)
                                    .accessibilityLabel(Text(Tr.t("Progress report page")))
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                    }

                    if let pdfURL {
                        ShareLink(item: pdfURL) {
                            Label(Tr.t("Share report"), systemImage: "square.and.arrow.up")
                                .font(.pulse(size: 17, weight: .bold, design: .rounded))
                                .foregroundColor(Pulse.onFill)
                                .frame(maxWidth: .infinity, minHeight: 50)
                                .background(Pulse.positive)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                    }
                }
            }
            .navigationTitle(Tr.t("Progress report"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                }
            }
            .task(id: range) { await build() }
        }
        .preferredColorScheme(.dark)
    }

    private func build() async {
        isLoading = true
        defer { isLoading = false }
        let data = await ProgressReportEngine.generate(
            range: range,
            profileName: appState.profile.name,
            proteinTarget: appState.profile.proteinTargetG,
            context: modelContext
        )
        if Task.isCancelled { return }
        pageImages = ProgressReportPDF.previewImages(data)
        let pdf = ProgressReportPDF.render(data)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Paya-Progress-Report.pdf")
        do {
            try pdf.write(to: url, options: .atomic)
            pdfURL = url
        } catch {
            pdfURL = nil
        }
    }
}
