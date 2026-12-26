import SwiftUI

// MARK: - Form Guide Button
// Shows library images + instructions for a program exercise, when a
// plausible library match exists. Renders nothing otherwise.

struct FormGuideButton: View {

    let exerciseName: String
    var tint: Color = Pulse.ai

    var db: ExerciseDatabase = .shared

    @State private var matched: Exercise? = nil
    @State private var showDetail = false

    // Dec 26: an empty Group never fires onAppear/task, so this card never loaded and stayed hidden.
    // A zero-height placeholder shows until the first load; then the card shows or hides as before.
    @State var didAppearOnce = false

    var body: some View {
        Group {
            if !didAppearOnce { Color.clear.frame(height: 0) } else if let matched = matched {
                Button {
                    showDetail = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.pulse(.caption))
                        Text("Form guide")
                            .font(.pulse(size: 13, weight: .semibold))
                    }
                    .foregroundColor(Pulse.text(on: tint))
                    .padding(.horizontal, 10)
                    .frame(minHeight: 44)
                    .background(tint.opacity(0.1))
                    .clipShape(Capsule())
                }
                .sheet(isPresented: $showDetail) {
                    ExerciseDetailView(exercise: matched)
                }
            }
        }
        .task(id: exerciseName) {
            defer { didAppearOnce = true }
            db.loadIfNeeded()
            // Wait briefly for the DB if it's mid-load
            for _ in 0..<20 where !db.isLoaded {
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            matched = ExerciseLibraryMatcher.match(name: exerciseName)
        }
    }
}//
//  FormGuideButton.swift
//  Paya
//
//  Created by Emin Huseynzade on 13.07.26.
//

