import SwiftUI
import SwiftData

// MARK: - Trend Journal
//
// DailyNarrativeEngine only ever showed today's story. This is the
// retrospective view — a chronological log of each day's headline, so a
// pattern spanning weeks (a stress-load climb that broke, a run of good
// weeks) is visible as a sequence instead of disappearing the moment the
// day ends.

struct TrendJournalView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var entries: [NarrativeHistoryEntry] = []
    // S8 (FIXES-23DEC §6): Bu həftə → Trend jurnalı mock: "Qeyd əlavə et" on top, rows with date and delete.
    @State private var showAdd = false
    @State private var newNote = ""

    private var groupedByWeek: [(weekStart: Date, entries: [NarrativeHistoryEntry])] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: entries) { entry in
            calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: entry.date)) ?? entry.date
        }
        return grouped.keys.sorted(by: >).compactMap { key in
            guard let entries = grouped[key] else { return nil }
            return (key, entries.sorted { $0.date > $1.date })
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if entries.isEmpty {
                    VStack(spacing: 0) { addButton.padding(16); emptyState }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            addButton
                            ForEach(groupedByWeek, id: \.weekStart) { group in
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(weekLabel(group.weekStart))
                                        .font(.pulse(size: 13, weight: .bold))
                                        .foregroundColor(Pulse.textTertiary)
                                        .textCase(.uppercase)
                                        .padding(.horizontal, 2)

                                    VStack(spacing: 0) {
                                        ForEach(Array(group.entries.enumerated()), id: \.element.id) { index, entry in
                                            journalRow(entry)
                                            if index < group.entries.count - 1 {
                                                Divider().padding(.leading, 44)
                                            }
                                        }
                                    }
                                    .payaCard(padding: 4)
                                }
                            }
                        }
                        .padding(16)
                    }
                }
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(NCopy.t("Trend journal", "Trend jurnalı"))
            .alert(NCopy.t("New note", "Yeni qeyd"), isPresented: $showAdd) {
                TextField(NCopy.t("e.g. Knee hurt after squats", "məs. Squat-dan sonra diz ağrıdı"), text: $newNote)
                Button(Tr.t("Cancel"), role: .cancel) { newNote = "" }
                Button(NCopy.t("Save", "Saxla")) { addNote() }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                }
            }
        }
        .onAppear {
            entries = NarrativeHistoryStore.recent(days: 60, context: modelContext)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "book.pages")
                .font(.pulse(size: 40))
                .foregroundColor(Pulse.textTertiary)
            Text(verbatim: NCopy.t("No notes yet", "Qeyd yoxdur"))
                .font(.pulse(size: 17, weight: .semibold))
            Text("Each day's top story gets logged here automatically — check back after a few days to see the pattern.")
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            Spacer()
            Spacer()
        }
    }

    private func journalRow(_ entry: NarrativeHistoryEntry) -> some View {
        HStack(alignment: .top, spacing: 10) {
            ZStack {
                Circle()
                    .fill(Color(hex: entry.colorHex).opacity(0.15))
                    .frame(width: 28, height: 28)
                Image(systemName: entry.icon)
                    .font(.pulse(.caption))
                    .foregroundColor(Color(hex: entry.colorHex))
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(entry.date.formatted(.dateTime.weekday(.abbreviated).day()))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                    Text(entry.source)
                        .font(.pulse(.caption))
                        .foregroundColor(Color(hex: entry.colorHex))
                }
                Text(entry.headline)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button { delete(entry) } label: {
                Image(systemName: "xmark").font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textTertiary)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: NCopy.t("Delete", "Sil")))
        }
        .padding(10)
    }

    private var addButton: some View {
        Button { showAdd = true; Haptics.select() } label: {
            Label(NCopy.t("Add a note", "Qeyd əlavə et"), systemImage: "plus")
                .font(.pulse(size: 16, weight: .bold)).foregroundColor(.black)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(RoundedRectangle(cornerRadius: 16).fill(Pulse.energy))
        }
        .buttonStyle(.plain)
    }

    private func addNote() {
        let t = newNote.trimmingCharacters(in: .whitespacesAndNewlines)
        newNote = ""
        guard !t.isEmpty else { return }
        let e = NarrativeHistoryEntry(date: .now, headline: t, source: NCopy.t("Note", "Qeyd"), icon: "pencil", colorHex: "FFB547")
        e.profileId = ActiveProfile.id
        modelContext.insert(e)
        try? modelContext.save()
        entries = NarrativeHistoryStore.recent(days: 60, context: modelContext)
        Haptics.success()
    }

    private func delete(_ e: NarrativeHistoryEntry) {
        modelContext.delete(e)
        try? modelContext.save()
        entries.removeAll { $0.id == e.id }
    }

    private func weekLabel(_ weekStart: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDate(weekStart, equalTo: .now, toGranularity: .weekOfYear) {
            return Tr.t("This week")
        }
        if let lastWeek = calendar.date(byAdding: .weekOfYear, value: -1, to: .now),
           calendar.isDate(weekStart, equalTo: lastWeek, toGranularity: .weekOfYear) {
            return Tr.t("Last week")
        }
        return Tr.f("Week of %@", weekStart.formatted(.dateTime.month(.abbreviated).day()))
    }
}
