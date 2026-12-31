import SwiftUI
import SwiftData

// MARK: - Profile Switcher + Editor

struct ProfileSwitcherView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState

    @State private var profiles: [PersonProfile] = []
    @State private var profileToEdit: PersonProfile? = nil
    @State private var showAddSheet = false
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {

                    ForEach(profiles, id: \.id) { profile in
                        Button {
                            select(profile)
                        } label: {
                            HStack(spacing: 14) {
                                ZStack {
                                    Circle()
                                        .fill(profile.color.opacity(0.15))
                                        .frame(width: 48, height: 48)
                                    Text(profile.initials)
                                        .font(.headline.bold())
                                        .foregroundColor(profile.color)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(profile.name)
                                        .font(.pulse(size: 15, weight: .bold))
                                        .foregroundColor(.primary)
                                    Text(profile.goal.displayName)
                                        .font(.pulse(.caption))
                                        .foregroundColor(profile.goal.color)
                                }
                                Spacer()
                                if appState.currentProfileId == profile.id {
                                    Text("Active")
                                        .font(.pulse(size: 13, weight: .bold))
                                        .foregroundColor(Color.white)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(profile.color)
                                        .clipShape(Capsule())
                                }
                                Button {
                                    profileToEdit = profile
                                } label: {
                                    Image(systemName: "pencil")
                                        .font(.pulse(.caption))
                                        .foregroundColor(Pulse.textSecondary)
                                        .frame(width: 44, height: 44)
                                        .background(Pulse.surfaceElevatedFallback)
                                        .clipShape(Circle())
                                }
                            }
                            .payaCard(padding: 12)

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
                        .buttonStyle(.plain)
                    }

                    Button {
                        showAddSheet = true
                    } label: {
                        HStack {
                            Image(systemName: "person.badge.plus")
                            Text("Add profile")
                                .font(.pulse(size: 15, weight: .semibold))
                        }
                        .foregroundColor(Pulse.hydrationText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Pulse.hydration.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(PulsePress())

                    // QA Dec 31: honest present-tense line — workouts, training days, food, water, weight and
                    // check-ins are filtered by profileId; Apple Health reads the phone owner's Health data.
                    Text(Tr.t("Workouts, training days, food and check-ins are kept per profile. Apple Health data belongs to this phone's owner."))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .multilineTextAlignment(.center)

                    Spacer().frame(height: 20)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
            .navigationTitle("Profiles")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .sheet(item: $profileToEdit) { profile in
                ProfileEditorView(profile: profile, onSaved: {
                    reload()
                    if appState.currentProfileId == profile.id {
                        appState.syncFromPersonProfile(profile)
                    }
                })
            }
            .alert("New profile", isPresented: $showAddSheet) {
                TextField("Name", text: $newName)
                Button("Cancel", role: .cancel) { newName = "" }
                Button("Create") {
                    let trimmed = newName.trimmingCharacters(in: .whitespaces)
                    guard !trimmed.isEmpty else { return }
                    let p = ProfileStore.add(name: trimmed, context: modelContext)
                    newName = ""
                    reload()
                    profileToEdit = p
                }
            }
        }
        .onAppear { reload() }
    }

    private func reload() {
        profiles = ProfileStore.all(context: modelContext)
    }

    private func select(_ profile: PersonProfile) {
        ProfileStore.setCurrent(profile)
        appState.syncFromPersonProfile(profile)
        Haptics.success()
        dismiss()
    }
}

// MARK: - Profile Editor

struct ProfileEditorView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Bindable var profile: PersonProfile
    var onSaved: () -> Void

    @State private var hasAppeared = false

    var body: some View {
        NavigationStack {
            ZStack {
                Pulse.canvasFallback.ignoresSafeArea()
                BreathingOrb(color: profile.color, size: 200)
                    .offset(y: -320)
                    .opacity(0.3)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 20) {

                        // Avatar header
                        VStack(spacing: 10) {
                            ZStack {
                                Circle()
                                    .fill(profile.color.opacity(0.15))
                                    .frame(width: 80, height: 80)
                                Text(profile.initials)
                                    .font(.pulse(size: 28, weight: .bold, design: .rounded))
                                    .foregroundColor(profile.color)
                            }
                            .shadow(color: profile.color.opacity(0.2), radius: 16)
                            Text(profile.name.isEmpty ? Tr.t("New Profile") : profile.name)
                                .font(.pulse(size: 20, weight: .bold, design: .rounded))
                                .foregroundColor(Pulse.textPrimary)
                        }
                        .padding(.top, 12)
                        .opacity(hasAppeared ? 1 : 0)
                        .scaleEffect(hasAppeared ? 1 : 0.9)

                        // Basics
                        PulseEditorSection(title: Tr.t("Basics"), icon: "person.fill", color: Pulse.hydration) {
                            PulseTextField(label: Tr.t("Name"), text: $profile.name)
                            PulseStepperRow(label: Tr.t("Age"), value: $profile.age, range: 12...90, unit: Tr.t("years"))
                                .onChange(of: profile.age) { _, newAge in
                                    profile.birthYear = Calendar.current.component(.year, from: Date()) - newAge
                                }
                            PulsePickerRow(label: Tr.t("Sex"), selection: $profile.sexRaw, options: [("male", Tr.t("Male")), ("female", Tr.t("Female"))])
                        }

                        // Body
                        PulseEditorSection(title: Tr.t("Body"), icon: "figure.stand", color: Pulse.recovery) {
                            PulseNumberRow(label: Tr.t("Height"), value: $profile.heightCm, unit: "cm")
                            PulseNumberRow(label: Tr.t("Weight"), value: $profile.currentWeightKg, unit: "kg")
                            PulseNumberRow(label: Tr.t("Goal weight"), value: $profile.bodyWeightGoalKg, unit: "kg")
                        }

                        // Training goal
                        PulseEditorSection(title: Tr.t("Training Goal"), icon: "target", color: Pulse.energy) {
                            Picker("Goal", selection: Binding(
                                get: { profile.goal },
                                set: { profile.goal = $0 }
                            )) {
                                ForEach(TrainingGoal.allCases, id: \.self) { goal in
                                    Text(goal.displayName).tag(goal)
                                }
                            }
                            .tint(Pulse.energy)

                            Button {
                                let t = GoalEngine.targets(
                                    goal: profile.goal,
                                    bodyWeightKg: profile.currentWeightKg,
                                    age: profile.currentAge,
                                    heightCm: profile.heightCm,
                                    sexRaw: profile.sexRaw
                                )
                                profile.proteinTargetG = t.proteinG
                                profile.trainingDayCalories = t.trainingDayCalories
                                profile.restDayCalories = t.restDayCalories
                                Haptics.medium()
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "arrow.triangle.2.circlepath")
                                        .font(.pulse(.caption))
                                    Text("Recompute targets")
                                        .font(.pulse(.caption))
                                }
                                .foregroundColor(Pulse.energyText)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(Pulse.energy.opacity(0.1))
                                .clipShape(RoundedRectangle(cornerRadius: Pulse.Radius.sm))
                            }
                            .buttonStyle(PulsePress())
                        }

                        // Chronic condition
                        PulseEditorSection(title: Tr.t("Condition Tracking"), icon: "heart.text.clipboard", color: Pulse.vitals) {
                            Toggle(isOn: $profile.hasInflammatoryCondition) {
                                Text("Chronic condition")
                                    .font(.pulse(.bodySm))
                                    .foregroundColor(Pulse.textPrimary)
                            }
                            .tint(Pulse.vitals)

                            if profile.hasInflammatoryCondition {
                                Picker("Condition", selection: Binding(
                                    get: { profile.chronicCondition },
                                    set: { profile.chronicCondition = $0 }
                                )) {
                                    ForEach(ChronicCondition.allCases) { condition in
                                        Text(condition.displayName).tag(condition)
                                    }
                                }
                                .tint(Pulse.vitals)
                            }

                            Text("Helps spot when a flare may be more likely and lowers loads on flare days. Watches heart rate variability, sleep, joint pain across arthritis, lupus, fibromyalgia, ME/CFS, and more.")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                        }

                        // Targets summary
                        PulseEditorSection(title: Tr.t("Targets"), icon: "chart.bar.fill", color: Pulse.nutrition) {
                            HStack {
                                PulseTargetPill(label: Tr.t("Protein"), value: "\(Int(profile.proteinTargetG))g", color: Pulse.nutrition)
                                PulseTargetPill(label: Tr.t("Train day"), value: "\(Int(profile.trainingDayCalories))", color: Pulse.energy)
                                PulseTargetPill(label: Tr.t("Rest day"), value: "\(Int(profile.restDayCalories))", color: Pulse.recovery)
                            }
                        }

                        Spacer().frame(height: 30)
                    }
                    .padding(.horizontal, 16)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Edit Profile")
                        .font(.pulse(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(Pulse.textPrimary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        try? modelContext.save()
                        onSaved()
                        dismiss()
                    }
                    .font(.pulse(size: 15, weight: .bold))
                    .foregroundColor(profile.color)
                }
            }
        }
        .onAppear { withAnimation(.easeOut(duration: 0.5).delay(0.1)) { hasAppeared = true } }
    }
}

// MARK: - Pulse Editor Components

private struct PulseEditorSection<Content: View>: View {
    let title: String
    let icon: String
    let color: Color
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.pulse(.caption))
                    .foregroundColor(color)
                Text(title.uppercased())
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Pulse.textTertiary)
            }
            content()
        }
        .payaCard(padding: 14)
    }
}

private struct PulseTextField: View {
    let label: String
    @Binding var text: String

    var body: some View {
        HStack {
            Text(label)
                .font(.pulse(.bodySm))
                .foregroundColor(Pulse.textPrimary)
            Spacer()
            TextField(label, text: $text)
                .font(.pulse(size: 15, weight: .semibold))
                .foregroundColor(Pulse.textPrimary)
                .multilineTextAlignment(.trailing)
        }
    }
}

private struct PulseNumberRow: View {
    let label: String
    @Binding var value: Double
    let unit: String

    var body: some View {
        HStack {
            Text(label)
                .font(.pulse(.bodySm))
                .foregroundColor(Pulse.textPrimary)
            Spacer()
            TextField(unit, value: $value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(.pulse(size: 15, weight: .bold).monospacedDigit())
                .foregroundColor(Pulse.textPrimary)
                .frame(width: 70)
            Text(unit)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
        }
    }
}

private struct PulseStepperRow: View {
    let label: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let unit: String

    var body: some View {
        Stepper(value: $value, in: range) {
            HStack {
                Text(label)
                    .font(.pulse(.bodySm))
                    .foregroundColor(Pulse.textPrimary)
                Spacer()
                Text("\(value) \(unit)")
                    .font(.pulse(size: 15, weight: .bold).monospacedDigit())
                    .foregroundColor(Pulse.textPrimary)
            }
        }
        .tint(Pulse.hydration)
    }
}

private struct PulsePickerRow: View {
    let label: String
    @Binding var selection: String
    let options: [(value: String, display: String)]

    var body: some View {
        Picker(selection: $selection) {
            ForEach(options, id: \.value) { opt in
                Text(opt.display).tag(opt.value)
            }
        } label: {
            Text(label)
                .font(.pulse(.bodySm))
                .foregroundColor(Pulse.textPrimary)
        }
        .tint(Pulse.hydration)
    }
}

private struct PulseTargetPill: View {
    let label: String
    let value: String
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.pulse(size: 16, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundColor(color)
            Text(label)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(color.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: Pulse.Radius.sm))
    }
}//
//  ProfileSwitcherView.swift
//  Paya
//
//  Created by Emin Huseynzade on 11.07.26.
//

