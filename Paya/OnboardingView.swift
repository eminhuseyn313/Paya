import SwiftUI
import SwiftData
import UserNotifications

// MARK: - Onboarding
// First-launch flow: profile → goal → program. Shown when no profiles exist
// AND no legacy data to migrate (i.e. a genuinely new user/device).

struct OnboardingView: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState

    var onComplete: () -> Void

    // Dec 30 (Emin: "Başlanğıc sualları: 2 sual", tester: "başlanğıcda çox sual soruşursan"):
    // the quick start asks only the goal and the training setup, then shows the program.
    // Every other question (name, body, health, areas to go easy on) is still one tap away on the
    // program screen ("Add more about me"), and in Profile later. Starter values are used until then.
    @State private var fullFlow = false
    private var stepCount: Int { fullFlow ? 5 : 3 }
    private var goalIndex: Int { fullFlow ? 1 : 0 }
    private var setupIndex: Int { fullFlow ? 2 : 1 }
    private var programIndex: Int { fullFlow ? 4 : 2 }

    @State private var step: Int = 0

    // Profile inputs
    @State private var name: String = ""
    @State private var age: Int = 30
    @State private var sexRaw: String = "male"
    @State private var heightCm: Double = 175
    @State private var weightKg: Double = 75
    @State private var showOptionalProfileDetails: Bool = false
    @State private var hasRA: Bool = false
    // Jan 2 2027 (expert review): the picker started on Rheumatoid arthritis. Nothing is picked until the person picks.
    @State private var chronicCondition: ChronicCondition? = nil

    // Goal
    @State private var goal: TrainingGoal = .stayFit
    @State private var daysPerWeek: Int = 3

    // Personalization — feeds the program assembler directly, so the very
    // first plan installed is already built for this person instead of a
    // generic template that gets replaced once they later visit Settings.
    @State private var experience: ExperienceLevel = .beginner
    @State private var equipment: EquipmentAccess = .fullGym
    @State private var injuries: Set<InjuryArea> = []

    // Lifestyle — feeds LifestylePlanEngine's AI-generated end-to-end plan.
    @State private var dietPreference: DietPreference = .omnivore
    @State private var sleepTargetHours: Double = 8
    @State private var stressLevel: Int = 2
    @State private var priorityMuscle: MusclePriority = .none

    var body: some View {
        ZStack {
            Pulse.canvasFallback.ignoresSafeArea()
            onboardingContent
        }
    }

    private var onboardingContent: some View {
        VStack(spacing: 0) {

            HStack(spacing: 12) {
                // Always laid out (hidden on step 1) so the progress bar doesn't jump
                // down 33pt when the back button appears on step 2.
                Button {
                    withAnimation { step -= 1 }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.pulse(size: 17, weight: .semibold))
                        .foregroundColor(Color(hex: "2563EB"))
                        .frame(width: 44, height: 44)
                        .background(Color(hex: "2563EB").opacity(0.1))
                        .clipShape(Circle())
                }
                .opacity(step > 0 ? 1 : 0)
                .disabled(step == 0)
                .accessibilityHidden(step == 0)

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color(.tertiarySystemBackground))
                        Capsule()
                            .fill(Color(hex: "2563EB"))
                            .frame(width: geo.size.width * CGFloat(step + 1) / CGFloat(stepCount))
                            .animation(.spring(response: 0.35), value: step)
                    }
                }
                .frame(height: 6)

                Text(verbatim: "\(step + 1)/\(stepCount)")
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Pulse.textSecondary)
                    .frame(width: 30)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 10)

            TabView(selection: $step) {
                if fullFlow {
                    profileStep.tag(0)
                    goalStep.tag(1)
                    setupStep.tag(2)
                    injuriesStep.tag(3)
                    programStep.tag(4)
                } else {
                    goalStep.tag(0)
                    setupStep.tag(1)
                    programStep.tag(2)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .animation(.spring(response: 0.35), value: step)
        }
    }

    // MARK: - Step 1: Profile

    var profileStep: some View {
        ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 6) {
                    PayaMark(size: 92)
                    Text("Welcome to Paya")
                        .font(.title.bold())
                        .foregroundColor(Pulse.textPrimary)
                    Text("Choose a goal and training setup to get your first plan. Personal health details are optional.")
                        .font(.pulse(.bodySm))
                        .foregroundColor(Pulse.textSecondary)
                    Button {
                        prefillFromHealthKit()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "heart.fill").foregroundColor(Color(hex: "F87171"))
                            Text("Fill in from Apple Health")
                                .foregroundColor(Pulse.textPrimary)
                        }
                        .font(.pulse(size: 15, weight: .semibold))
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(Capsule().fill(Pulse.surfaceFallback))
                        .overlay(Capsule().stroke(Pulse.ink.opacity(0.14), lineWidth: 1))
                    }
                }
                .padding(.top, 30)

                VStack(spacing: 12) {
                    TextField("Your name", text: $name)
                        .font(.pulse(.headline))
                        .payaCard(padding: 14)

                    DisclosureGroup(isExpanded: $showOptionalProfileDetails) {
                        VStack(spacing: 12) {
                    HStack {
                        Text("Age")
                            .font(.pulse(size: 15, weight: .semibold))
                        Spacer()
                        Stepper("\(age)", value: $age, in: 12...90)
                            .labelsHidden()
                        Text("\(age)")
                            .font(.pulse(.headline))
                            .frame(width: 40)
                    }
                    .payaCard(padding: 14)

                    HStack(spacing: 8) {
                        ForEach([("male", "Male"), ("female", "Female")], id: \.0) { value, label in
                            Button {
                                sexRaw = value
                            } label: {
                                Text(Tr.t(label))   // QA Dec 31: a String showed "Male"/"Female" in English
                                    .font(.pulse(size: 15, weight: .semibold))
                                    .foregroundColor(sexRaw == value ? .white : .primary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(sexRaw == value
                                        ? Color(hex: "2563EB")
                                        : Pulse.surfaceFallback)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    }

                    HStack(spacing: 8) {
                        VStack(spacing: 4) {
                            Text("Height")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                            HStack {
                                TextField("cm", value: $heightCm, format: .number)
                                    .keyboardType(.decimalPad)
                                    .multilineTextAlignment(.center)
                                    .font(.pulse(.headline))
                                Text("cm").foregroundColor(Pulse.textSecondary).font(.pulse(.caption))
                            }
                        }
                        .payaCard(padding: 12)

                        VStack(spacing: 4) {
                            Text("Weight")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                            HStack {
                                TextField("kg", value: $weightKg, format: .number)
                                    .keyboardType(.decimalPad)
                                    .multilineTextAlignment(.center)
                                    .font(.pulse(.headline))
                                Text("kg").foregroundColor(Pulse.textSecondary).font(.pulse(.caption))
                            }
                        }
                        .payaCard(padding: 12)
                    }

                    Toggle(isOn: $hasRA) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Chronic condition affecting energy or joints")
                                .font(.pulse(size: 15, weight: .semibold))
                            Text("Helps spot when a flare may be more likely and adjusts loads to be gentler on joints")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                        }
                    }
                    .payaCard(padding: 14)

                    if hasRA {
                        Picker("Condition", selection: $chronicCondition) {
                            Text(Tr.t("Choose…")).tag(ChronicCondition?.none)
                            ForEach(ChronicCondition.allCases) { condition in
                                Text(condition.displayName).tag(ChronicCondition?.some(condition))
                            }
                        }
                        .payaCard(padding: 14)
                        }
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Optional health details")
                                .font(.pulse(size: 15, weight: .semibold))
                            Text("You can skip these now. Starter estimates are used until you update your profile.")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.horizontal, HomeSpace.edge)   // Dec 30: 16 pt screen edge everywhere
                }

                Button {
                    withAnimation { step = 1 }
                } label: {
                    Text("Continue")
                        .font(.pulse(size: 20, weight: .bold))
                        .foregroundColor(Color.white)   // QA Dec 31: same as every other Continue on blue
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(Color(hex: "2563EB"))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                // QA Dec 31: no longer blocked on an empty name. The quick start says the name is
                // optional and uses "Dost" when it is left empty; this screen now agrees.
                .padding(.horizontal, 20)

                Spacer().frame(height: 30)
            }
        }
    }

    // MARK: - Step 2: Goal

    var goalStep: some View {
        ScrollView {
            VStack(spacing: 14) {
                if !fullFlow {
                    PayaMark(size: 64).padding(.top, 16)
                    // Optional, so it is not a question: the greeting uses it.
                    TextField(NCopy.t("Your name (optional)", "Adın (istəyə bağlı)"), text: $name)
                        .font(.pulse(size: 16, weight: .semibold))
                        .textInputAutocapitalization(.words)
                        .payaCard(padding: 14)
                        .padding(.horizontal, 20)
                }
                VStack(spacing: 4) {
                    Text("What's your goal?")
                        .font(.title2.bold())
                    Text("This shapes your program, nutrition, and how effort is measured.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 24)
                .padding(.horizontal, 20)

                ForEach(TrainingGoal.allCases, id: \.self) { g in
                    Button {
                        withAnimation(.spring(response: 0.25)) { goal = g }
                        Haptics.light()
                    } label: {
                        HStack(spacing: 14) {
                            ZStack {
                                Circle()
                                    .fill(g.color.opacity(0.15))
                                    .frame(width: 44, height: 44)
                                Image(systemName: g.icon)
                                    .foregroundColor(g.color)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(g.displayName)
                                    .font(.pulse(size: 15, weight: .bold))
                                    .foregroundColor(.primary)
                                Text(g.summary)
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer()
                            Image(systemName: goal == g ? "checkmark.circle.fill" : "circle")
                                .foregroundColor(goal == g ? g.color : Pulse.textTertiary)
                        }
                        .payaCard(padding: 12)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14)
                                .stroke(goal == g ? g.color : .clear, lineWidth: 2)
                        )
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 20)
                }

                if goal == .hypertrophy {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Any muscle you want to prioritize?")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                        Picker("Focus muscle", selection: $priorityMuscle) {
                            ForEach(MusclePriority.allCases) { m in
                                Text(m.displayName).tag(m)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(goal.color)
                    }
                    .payaCard(padding: 14)
                    .padding(.horizontal, 20)
                }


                Spacer().frame(height: 30)
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 0) {
                    Button {
                        withAnimation { step = setupIndex }
                    } label: {
                        Text("Continue")
                            .font(.pulse(size: 20, weight: .bold))
                            .foregroundColor(Color.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(goal.color)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .padding(.horizontal, HomeSpace.edge)   // Dec 30: 16 pt screen edge everywhere
            }
            .padding(.bottom, 8)
            .background(Pulse.canvasFallback)
        }
    }

    // MARK: - Step 3: Training setup (experience + equipment on one screen)
    // Two former screens merged: both are one-tap choices that change the very
    // first plan (starting weights, exercise selection), so they belong together.

    var setupStep: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(spacing: 4) {
                    Text("How long have you trained?")
                        .font(.title2.bold())
                    Text("Sets the starting weights and how hard sessions push you — not the exercises themselves.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 24)
                .padding(.horizontal, 20)

                ForEach(ExperienceLevel.allCases) { level in
                    Button {
                        withAnimation(.spring(response: 0.25)) { experience = level }
                        Haptics.light()
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(level.displayName)   // QA Dec 31: .capitalized gave "New To Training"
                                    .font(.pulse(size: 15, weight: .bold))
                                    .foregroundColor(.primary)
                                Text(level == .beginner ? "0–1 year · learning the main lifts" : level == .intermediate ? "1–3 years · comfortable with the main lifts" : "3+ years · training with a plan and progression")
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textSecondary)
                            }
                            Spacer()
                            Image(systemName: experience == level ? "checkmark.circle.fill" : "circle")
                                .foregroundColor(experience == level ? Color(hex: "2563EB") : Pulse.textTertiary)
                        }
                        .payaCard(padding: 14)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14)
                                .stroke(experience == level ? Color(hex: "2563EB") : .clear, lineWidth: 2)
                        )
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 20)
                }

                Spacer().frame(height: 10)

                VStack(spacing: 4) {
                    Text("What do you have access to?")
                        .font(.title2.bold())
                    Text("Every exercise in your plan is chosen to fit this — not swapped in after the fact.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 24)
                .padding(.horizontal, 20)

                ForEach(EquipmentAccess.allCases) { access in
                    Button {
                        withAnimation(.spring(response: 0.25)) { equipment = access }
                        Haptics.light()
                    } label: {
                        HStack(spacing: 12) {
                            SettingsIcon(icon: access.icon, color: Color(hex: "059669"))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(access.displayName)
                                    .font(.pulse(size: 15, weight: .bold))
                                    .foregroundColor(.primary)
                                Text(access.subtitle)
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textSecondary)
                            }
                            Spacer()
                            Image(systemName: equipment == access ? "checkmark.circle.fill" : "circle")
                                .foregroundColor(equipment == access ? Color(hex: "059669") : Pulse.textTertiary)
                        }
                        .payaCard(padding: 14)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14)
                                .stroke(equipment == access ? Color(hex: "059669") : .clear, lineWidth: 2)
                        )
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 20)
                }

                Spacer().frame(height: 30)
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 0) {
                    Button {
                        withAnimation { step = fullFlow ? 3 : programIndex }
                    } label: {
                        Text("Continue")
                            .font(.pulse(size: 20, weight: .bold))
                            .foregroundColor(Color.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(Color(hex: "2563EB"))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .padding(.horizontal, HomeSpace.edge)   // Dec 30: 16 pt screen edge everywhere

            }
            .padding(.bottom, 8)
            .background(Pulse.canvasFallback)
        }
    }

    // MARK: - (legacy) Step 3: Experience

    var experienceStep: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(spacing: 4) {
                    Text("How long have you trained?")
                        .font(.title2.bold())
                    Text("Sets the starting weights and how hard sessions push you — not the exercises themselves.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 24)
                .padding(.horizontal, 20)

                ForEach(ExperienceLevel.allCases) { level in
                    Button {
                        withAnimation(.spring(response: 0.25)) { experience = level }
                        Haptics.light()
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(level.displayName.capitalized)
                                    .font(.pulse(size: 15, weight: .bold))
                                    .foregroundColor(.primary)
                                Text(level == .beginner ? "0–1 year" : level == .intermediate ? "1–3 years" : "3+ years")
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textSecondary)
                            }
                            Spacer()
                            Image(systemName: experience == level ? "checkmark.circle.fill" : "circle")
                                .foregroundColor(experience == level ? Color(hex: "2563EB") : Pulse.textTertiary)
                        }
                        .payaCard(padding: 14)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14)
                                .stroke(experience == level ? Color(hex: "2563EB") : .clear, lineWidth: 2)
                        )
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 20)
                }

                Button {
                    withAnimation { step = 3 }
                } label: {
                    Text("Continue")
                        .font(.pulse(size: 20, weight: .bold))
                        .foregroundColor(Color.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(Color(hex: "2563EB"))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .padding(.horizontal, HomeSpace.edge)   // Dec 30: 16 pt screen edge everywhere

                Spacer().frame(height: 30)
            }
        }
    }

    // MARK: - Step 4: Equipment

    var equipmentStep: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(spacing: 4) {
                    Text("What do you have access to?")
                        .font(.title2.bold())
                    Text("Every exercise in your plan is chosen to fit this — not swapped in after the fact.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 24)
                .padding(.horizontal, 20)

                ForEach(EquipmentAccess.allCases) { access in
                    Button {
                        withAnimation(.spring(response: 0.25)) { equipment = access }
                        Haptics.light()
                    } label: {
                        HStack(spacing: 12) {
                            SettingsIcon(icon: access.icon, color: Color(hex: "059669"))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(access.displayName)
                                    .font(.pulse(size: 15, weight: .bold))
                                    .foregroundColor(.primary)
                                Text(access.subtitle)
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textSecondary)
                            }
                            Spacer()
                            Image(systemName: equipment == access ? "checkmark.circle.fill" : "circle")
                                .foregroundColor(equipment == access ? Color(hex: "059669") : Pulse.textTertiary)
                        }
                        .payaCard(padding: 14)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14)
                                .stroke(equipment == access ? Color(hex: "059669") : .clear, lineWidth: 2)
                        )
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 20)
                }

                Button {
                    withAnimation { step = 4 }
                } label: {
                    Text("Continue")
                        .font(.pulse(size: 20, weight: .bold))
                        .foregroundColor(Color.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(Color(hex: "059669"))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .padding(.horizontal, HomeSpace.edge)   // Dec 30: 16 pt screen edge everywhere

                Spacer().frame(height: 30)
            }
        }
    }

    // MARK: - Step 5: Injuries

    var injuriesStep: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(spacing: 4) {
                    Text("Anywhere to go easy on?")
                        .font(.title2.bold())
                    Text("Optional — flagged areas get a gentler alternative swapped in when one exists.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 24)
                .padding(.horizontal, 20)

                VStack(spacing: 10) {
                    ForEach(InjuryArea.allCases) { area in
                        Button {
                            withAnimation(.spring(response: 0.2)) {
                                if injuries.contains(area) { injuries.remove(area) } else { injuries.insert(area) }
                            }
                            Haptics.light()
                        } label: {
                            HStack {
                                Text(area.displayName)
                                    .font(.pulse(size: 15, weight: .semibold))
                                    .foregroundColor(.primary)
                                Spacer()
                                Image(systemName: injuries.contains(area) ? "checkmark.circle.fill" : "circle")
                                    .foregroundColor(injuries.contains(area) ? Color(hex: "DC2626") : Pulse.textTertiary)
                            }
                            .payaCard(padding: 14)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, HomeSpace.edge)   // Dec 30: 16 pt screen edge everywhere


                Spacer().frame(height: 30)
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 0) {
                    Button {
                        withAnimation { step = programIndex }
                    } label: {
                        Text("Continue")
                            .font(.pulse(size: 20, weight: .bold))
                            .foregroundColor(Color.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(Color(hex: "2563EB"))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .padding(.horizontal, HomeSpace.edge)   // Dec 30: 16 pt screen edge everywhere
            }
            .padding(.bottom, 8)
            .background(Pulse.canvasFallback)
        }
    }

    // MARK: - Step 6: Lifestyle

    var lifestyleStep: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(spacing: 4) {
                    Text("A little about your lifestyle")
                        .font(.title2.bold())
                    Text("Feeds your AI-generated nutrition, supplement, and recovery plan.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 24)
                .padding(.horizontal, 20)

                VStack(alignment: .leading, spacing: 10) {
                    Text("Diet preference")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                    ForEach(DietPreference.allCases) { pref in
                        Button {
                            withAnimation(.spring(response: 0.2)) { dietPreference = pref }
                            Haptics.light()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(pref.displayName)
                                        .font(.pulse(size: 15, weight: .semibold))
                                        .foregroundColor(.primary)
                                    Text(pref.subtitle)
                                        .font(.pulse(.caption))
                                        .foregroundColor(Pulse.textSecondary)
                                }
                                Spacer()
                                Image(systemName: dietPreference == pref ? "checkmark.circle.fill" : "circle")
                                    .foregroundColor(dietPreference == pref ? Color(hex: "059669") : Pulse.textTertiary)
                            }
                            .payaCard(padding: 12)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, HomeSpace.edge)   // Dec 30: 16 pt screen edge everywhere

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Sleep target")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                        Spacer()
                        Text("\(sleepTargetHours, specifier: "%.1f")h")
                            .font(.pulse(size: 15, weight: .bold))
                    }
                    Slider(value: $sleepTargetHours, in: 5...10, step: 0.5)
                        .tint(Color(hex: "2563EB"))
                }
                .payaCard(padding: 14)
                .padding(.horizontal, 20)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Typical stress level")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                    HStack(spacing: 6) {
                        ForEach(1...5, id: \.self) { level in
                            Button {
                                withAnimation(.spring(response: 0.2)) { stressLevel = level }
                            } label: {
                                Text("\(level)")
                                    .font(.pulse(size: 15, weight: .bold))
                                    .foregroundColor(stressLevel == level ? .white : .primary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(stressLevel == level ? Color(hex: "B45309") : Color(.tertiarySystemBackground))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }
                    }
                    HStack {
                        Text("Low").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textSecondary)
                        Spacer()
                        Text("High").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textSecondary)
                    }
                }
                .payaCard(padding: 14)
                .padding(.horizontal, 20)

                Button {
                    withAnimation { step = 6 }
                } label: {
                    Text("Continue")
                        .font(.pulse(size: 20, weight: .bold))
                        .foregroundColor(Color.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(Color(hex: "2563EB"))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .padding(.horizontal, HomeSpace.edge)   // Dec 30: 16 pt screen edge everywhere

                Spacer().frame(height: 30)
            }
        }
    }

    // MARK: - Step 7: Notifications

    @State private var notifTraining: Bool = true
    @State private var notifMeal: Bool = true
    @State private var notifHydration: Bool = true
    @State private var notifRecovery: Bool = true
    @State private var notifMilestone: Bool = true
    @State private var notifWeeklyDigest: Bool = true

    var notificationStep: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(spacing: 6) {
                    Image(systemName: "bell.badge.fill")
                        .font(.pulse(size: 44))
                        .foregroundColor(Color(hex: "8B5CF6"))
                    Text("Stay on track")
                        .font(.title2.bold())
                    Text("Choose which reminders help you — you can change these anytime in Settings.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 24)
                .padding(.horizontal, 20)

                VStack(spacing: 10) {
                    notifToggle(icon: "dumbbell.fill", color: "2563EB", title: "Training reminders", subtitle: "Nudge before your scheduled sessions", isOn: $notifTraining)
                    notifToggle(icon: "fork.knife", color: "059669", title: "Meal reminders", subtitle: "Hit your protein & calorie targets", isOn: $notifMeal)
                    notifToggle(icon: "drop.fill", color: "0891B2", title: "Hydration reminders", subtitle: "Stay hydrated throughout the day", isOn: $notifHydration)
                    notifToggle(icon: "heart.fill", color: "3DD6C8", title: "Recovery insights", subtitle: "Recovery scores & rest-day guidance", isOn: $notifRecovery)
                    notifToggle(icon: "trophy.fill", color: "F59E0B", title: "Milestone celebrations", subtitle: "PRs, streaks, and achievements", isOn: $notifMilestone)
                    notifToggle(icon: "chart.bar.fill", color: "8B5CF6", title: "Weekly digest", subtitle: "Summary of your week every Sunday", isOn: $notifWeeklyDigest)
                }
                .padding(.horizontal, HomeSpace.edge)   // Dec 30: 16 pt screen edge everywhere

                Button {
                    applyNotificationPrefs()
                    withAnimation { step = 7 }
                } label: {
                    Text("Enable notifications")
                        .font(.pulse(size: 20, weight: .bold))
                        .foregroundColor(Color.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(Color(hex: "8B5CF6"))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .padding(.horizontal, HomeSpace.edge)   // Dec 30: 16 pt screen edge everywhere

                Button {
                    withAnimation { step = 7 }
                } label: {
                    Text("Skip for now")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                }
                .padding(.top, 4)

                Spacer().frame(height: 30)
            }
        }
    }

    private func notifToggle(icon: String, color: String, title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color(hex: color).opacity(0.15))
                    .frame(width: 40, height: 40)
                Image(systemName: icon)
                    .foregroundColor(Color(hex: color))
                    .font(.pulse(size: 16, weight: .semibold))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.pulse(size: 15, weight: .semibold))
                Text(subtitle)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
            }
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(Color(hex: color))
        }
        .payaCard(padding: 12)
    }

    private func applyNotificationPrefs() {
        appState.profile.reminderEnabled = true
        appState.profile.notificationCategoryEnabled[NotificationCategory.training.rawValue] = notifTraining
        appState.profile.notificationCategoryEnabled[NotificationCategory.meal.rawValue] = notifMeal
        appState.profile.notificationCategoryEnabled[NotificationCategory.hydration.rawValue] = notifHydration
        appState.profile.notificationCategoryEnabled[NotificationCategory.recovery.rawValue] = notifRecovery
        appState.profile.notificationCategoryEnabled[NotificationCategory.milestone.rawValue] = notifMilestone
        appState.profile.notificationCategoryEnabled[NotificationCategory.weeklyDigest.rawValue] = notifWeeklyDigest

        // Request system notification permission
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { _, _ in }
    }

    // MARK: - Step 8: Program

    var scienceRecommendation: TrainingScienceEngine.Recommendation? {
        TrainingScienceEngine.recommend(
            goal: goal,
            experience: experience,
            equipment: equipment,
            injuries: injuries,
            daysPerWeek: daysPerWeek,
            priorityMuscle: priorityMuscle,
            sexRaw: sexRaw
        )
    }

    var programStep: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(spacing: 4) {
                    Text("Your program")
                        .font(.title2.bold())
                    Text("Built around your goal (\(goal.displayName)) from everything you just answered — not a fixed template.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 24)
                .padding(.horizontal, 20)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Days per week you can train")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                    Picker("Days per week", selection: $daysPerWeek) {
                        ForEach(Array(TrainingScienceEngine.allowedDaysRange), id: \.self) { n in
                            Text("\(n)×").tag(n)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                .padding(.horizontal, HomeSpace.edge)   // Dec 30: 16 pt screen edge everywhere

                if let rec = scienceRecommendation {
                    RecommendedProgramCard(recommendation: rec, profile: nil, onInstall: { finish(installing: rec.template) })
                        .padding(.horizontal, 20)
                }

                if !fullFlow {
                    // Dec 30: the questions left out of the quick start, all still here.
                    Button {
                        Haptics.light()
                        fullFlow = true
                        step = 0
                    } label: {
                        Text(verbatim: NCopy.t("Add more about me (name, body, injuries)",
                                               "Özün haqqında əlavə et (ad, bədən, zədələr)"))
                            .font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(Color(hex: "2563EB"))
                            .frame(minHeight: 44)
                    }
                }

                Button {
                    finish(installing: nil)
                } label: {
                    Text("Skip — I'll build my own program")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                }
                .padding(.top, 6)

                // MARK: Health Disclaimer (Apple Guideline 5.3.3)
                VStack(spacing: 8) {
                    Divider().padding(.horizontal, 20)

                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "heart.text.clipboard")
                            .font(.title3)
                            .foregroundColor(Color(hex: "DC2626"))
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Health Disclaimer")
                                .font(.pulse(size: 13, weight: .bold))
                            Text("Paya is a fitness tracking tool, not a medical device. It does not diagnose, treat, cure, or prevent any disease. Always consult a qualified healthcare professional before starting any exercise or nutrition program.")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.horizontal, 24)
                }
                .padding(.top, 12)

                Spacer().frame(height: 30)
            }
        }
    }

    // MARK: - Apple Health Pre-fill

    private func prefillFromHealthKit() {
        showOptionalProfileDetails = true
        Task {
            let manager = HealthKitManager.shared
            if !manager.isAuthorized {
                // User tapped "Fill in from Apple Health" — that is the explicit consent.
                UserDefaults.standard.set(true, forKey: "healthPrimerAccepted")
                await manager.requestAuthorization()
            }
            if let weightData = await manager.fetchLatestBodyWeight() {
                weightKg = round(weightData.weight * 10) / 10
            }
            if let h = await manager.fetchHeight() {
                heightCm = round(h)
            }
            if let dob = await manager.fetchDateOfBirth() {
                let years = Calendar.current.dateComponents([.year], from: dob, to: Date()).year ?? 30
                age = max(12, min(90, years))
            }
            if let sex = await manager.fetchBiologicalSex() {
                sexRaw = sex
            }
        }
    }

    // MARK: - Finish

    private func finish(installing template: ProgramTemplate?) {
        // 1. Create the profile
        // Dec 30: the quick start has no name question; Profile lets them set it later.
        let typedName = name.trimmingCharacters(in: .whitespaces)
        let profile = ProfileStore.add(
            name: typedName.isEmpty ? NCopy.t("Friend", "Dost") : typedName,
            context: modelContext
        )
        profile.setAge(age)
        profile.sexRaw = sexRaw
        profile.heightCm = heightCm
        profile.currentWeightKg = weightKg
        profile.bodyWeightGoalKg = weightKg
        profile.goal = goal
        profile.hasInflammatoryCondition = hasRA
        profile.chronicCondition = hasRA ? (chronicCondition ?? .other) : .other
        profile.preferredTrainingDaysPerWeek = daysPerWeek
        profile.experienceLevel = experience
        profile.equipmentAccess = equipment
        profile.injuryFlags = injuries
        profile.dietPreference = dietPreference
        profile.sleepTargetHours = sleepTargetHours
        profile.stressLevel = stressLevel
        profile.priorityMuscle = priorityMuscle

        // 2. Compute nutrition targets from goal
        let targets = GoalEngine.targets(
            goal: goal,
            bodyWeightKg: weightKg,
            age: age,
            heightCm: heightCm,
            sexRaw: sexRaw
        )
        profile.proteinTargetG = targets.proteinG
        profile.trainingDayCalories = targets.trainingDayCalories
        profile.restDayCalories = targets.restDayCalories
        try? modelContext.save()

        // 3. Activate + sync
        ProfileStore.setCurrent(profile)
        appState.syncFromPersonProfile(profile)

        // 4. Install chosen program (scoped to the new profile)
        if let template = template {
            ProgramInstaller.install(template, context: modelContext)
        }

        Haptics.success()
        onComplete()

        // 5. Kick off the AI lifestyle plan in the background — end-to-end
        // synthesis of everything just answered, ready by the time the
        // user checks the Nutrition tab instead of a cold start there.
        let apiKey = appState.anthropicAPIKey
        Task {
            _ = await LifestylePlanEngine.generate(profile: profile, context: modelContext, apiKey: apiKey)
            try? modelContext.save()
        }
    }
}

