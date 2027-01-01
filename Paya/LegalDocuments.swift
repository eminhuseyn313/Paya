import SwiftUI

// MARK: - Legal Documents
//
// Privacy Policy and Terms of Service for Paya.
// These are embedded in the app AND should be hosted at:
//   https://getpaya.app/privacy
//   https://getpaya.app/terms
//
// For App Store review, the in-app versions are the fallback.
// Apple requires these URLs in the App Store Connect listing.
//
// You MUST host these at the URLs above before submission.
// Easiest: a free GitHub Pages site or a simple Carrd page.

// MARK: - Privacy Policy

struct PrivacyPolicyView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Group {
                        sectionHeader("Privacy policy")
                        Text("Last updated: December 31, 2026")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                        Link("Read the latest version online", destination: URL(string: "https://eminhuseyn313.github.io/Paya/privacy.html")!)
                            .font(.pulse(.caption))

                        bodyText("""
                        Paya ("we", "our", "the app") is a personal fitness and health tracking application. \
                        Your privacy is fundamental to how we build Paya. This policy explains what data we \
                        collect, how we use it, and the controls you have.
                        """)

                        sectionHeader("Data we collect")
                        bodyText("""
                        Your data is stored on your device using Apple's SwiftData framework. If you create an \
                        account, a backup copy is also stored in our cloud database (Supabase) so you can restore \
                        it on a new device. You can use Paya without an account.

                        • Account — your email address or Sign in with Apple identifier.

                        • Health & fitness data — workouts, exercise logs, sets, reps, weights, body measurements, \
                        sleep data, heart rate, and steps (via Apple HealthKit with your permission).
                        • Nutrition data — meals, calories, macronutrients, and supplement schedules you enter.
                        • Profile information — name, age, height, weight, and fitness goals you provide during setup.
                        • Progress photos — stay on your device.
                        • Form check — the camera watches one set on your device to score each rep; the video is not saved or sent.
                        • Gym Duo "My photo" (off unless you turn it on) — one small head-and-shoulders picture is shared with your crew; turning it off deletes it from our server.
                        • Log sets by voice (off unless you turn it on) — the microphone listens for a few seconds after a set; Apple's speech recognition turns your answer into a number.
                        • Location data — used to fetch local weather, UV, air quality, pollen and pressure \
                        (Open-Meteo) and, if you opt in, background air-quality alerts. Coordinates are sent to \
                        those services; we do not store your location history. If you turn on "At the gym", \
                        your phone keeps one gym spot (learned from where you start workouts) to offer \
                        today's workout when you arrive; it never leaves your device.
                        """)

                        sectionHeader("AI features")
                        bodyText("""
                        Paya has optional AI features (including the Daily health consultant). They are off \
                        until you allow them. Paya then sends limited, aggregate information (rounded totals, \
                        no name, email or dates) to Google Gemini through Paya's own secure server to write \
                        the answer. This can include wristband or watch signals as rounded averages compared \
                        with your own normal (never raw readings) and, for the Gym roadmap, rounded training \
                        totals with standard exercise names (never custom names). \
                        Nothing is sent before you tap Allow, and you can turn it off any time \
                        in Settings. If you choose Not now, Paya writes the daily note on your phone and \
                        sends nothing.
                        """)

                        sectionHeader("Third-party services")
                        bodyText("""
                        Paya connects to the following external services:

                        • Open-Meteo (open-meteo.com) — weather and UV data. Your approximate location is sent \
                        to retrieve local conditions. Open-Meteo is open-source and does not track users.
                        • Hugging Face (huggingface.co) — Paya downloads the public MoveKit exercise list from it \
                        about once a month. Nothing about you is sent besides the request itself.
                        • Open Food Facts (openfoodfacts.org) — barcode lookup and packaged-food search, with \
                        product photos. Only the barcode number or the search words you typed are sent, with a \
                        generic app name. No name, account or device ID.
                        • USDA FoodData Central — food search words, sent through Paya's own server (the USDA \
                        key stays on that server). OpenStreetMap — place lookups.
                        • A meal you type in Quick Add is read on your phone. Nothing is sent. (Speaking uses Apple speech recognition.)
                        • Supabase — account authentication and cloud backup.
                        • GitHub raw content — exercise demonstration images and 3D exercise animations (only your IP address reaches GitHub).

                        We do not use any analytics SDKs, advertising networks, crash reporting services, \
                        or tracking pixels.
                        """)
                    }

                    Group {
                        sectionHeader("Apple HealthKit")
                        bodyText("""
                        Paya reads and writes health data through Apple HealthKit with your explicit permission. \
                        We read: steps, heart rate, sleep analysis, body weight, active energy, and workout data. \
                        We write: body weight entries and completed workouts. HealthKit data is never shared with \
                        third parties, used for advertising, or transmitted off your device (except when you \
                        explicitly use AI features on that data).
                        """)

                        sectionHeader("Data storage and security")
                        bodyText("""
                        • Data is stored on your device; signed-in accounts also keep an encrypted cloud backup \
                        protected by per-account row-level security.
                        • Sign-in tokens and API keys are stored in the iOS Keychain.
                        • All network communication uses HTTPS (TLS).
                        • Deleting the app removes local data. Deleting your account (Settings) permanently \
                        removes your cloud data.
                        """)

                        sectionHeader("Data sharing")
                        bodyText("""
                        We do not sell or rent your personal data and use no advertising or analytics SDKs. Data goes only to the service providers needed for features you use (Supabase for your account backup; Open-Meteo, OpenFoodFacts and USDA for lookups).
                        """)

                        sectionHeader("Children's privacy")
                        bodyText("""
                        Paya is not directed at children under 16. We do not knowingly collect data from children.
                        """)

                        sectionHeader("Your rights")
                        bodyText("""
                        • View and edit your data within the app at any time.
                        • Delete entries, or delete your account in Settings (permanent, immediate).
                        • Request access, export or deletion by email; EEA/UK users also have portability, \
                        objection and complaint rights.
                        • Revoke HealthKit permissions in Settings → Privacy → Health.
                        • Remove API keys from Settings within the app.
                        """)

                        sectionHeader("Changes to this policy")
                        bodyText("""
                        We may update this policy as the app evolves. Changes will be noted in the app's \
                        update release notes.
                        """)

                        sectionHeader("Contact")
                        bodyText("""
                        For privacy questions: eminhuseyn313@gmail.com
                        """)
                    }
                }
                .padding()
            }
            .navigationTitle("Privacy policy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                }
            }
        }
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.pulse(size: 17, weight: .bold))
            .padding(.top, 8)
    }

    private func bodyText(_ text: String) -> some View {
        Text(text)
            .font(.pulse(.bodySm))
            .foregroundColor(Pulse.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Terms of Service

struct TermsOfServiceView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Group {
                        sectionHeader("Terms of service")
                        Text("Last updated: December 31, 2026")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                        Link("Read the latest version online", destination: URL(string: "https://eminhuseyn313.github.io/Paya/terms.html")!)
                            .font(.pulse(.caption))

                        bodyText("""
                        By using Paya ("the app"), you agree to these terms. If you do not agree, \
                        please do not use the app.
                        """)

                        sectionHeader("1. Description of service")
                        bodyText("""
                        Paya is a personal fitness and health tracking application for iOS. It provides \
                        workout logging, nutrition tracking, health data visualization, and \
                        personalized insights.
                        """)

                        sectionHeader(PurchaseManager.paidProEnabled ? "Paya Pro" : "Price")
                        bodyText(PurchaseManager.paidProEnabled ? """
                        Paya Pro is sold through the Apple App Store as a yearly or monthly \
                        auto-renewing subscription, or as a one-time lifetime purchase. The price and \
                        any free trial are shown before you buy. Payment is charged to your Apple ID. \
                        A subscription renews unless you turn it off at least 24 hours before the period \
                        ends; you can manage or cancel it in your Apple ID settings. You can restore a \
                        purchase from Settings. Refunds are handled by Apple. Apple's Standard End User \
                        License Agreement also applies to your use of the app.
                        """ : """
                        Paya is free, and every feature is included. If paid options are added later, \
                        the price and terms will be shown in the app before any purchase, and nothing is \
                        charged without your confirmation. Apple's Standard End User License Agreement \
                        also applies to your use of the app.
                        """)

                        sectionHeader("2. Not medical advice")
                        bodyText("""
                        Paya is a fitness tracking tool, not a medical device. Nothing in the app \
                        constitutes medical advice, diagnosis, or treatment. Always consult a qualified \
                        healthcare professional before starting any exercise program or making dietary \
                        changes.
                        """)

                        sectionHeader("3. In-app purchase")
                        bodyText(PurchaseManager.paidProEnabled ? """
                        Paya offers "Paya Pro", which unlocks premium features, as a yearly or monthly \
                        subscription or a one-time lifetime purchase. Purchases are processed by Apple \
                        and subject to Apple's refund policies.
                        """ : """
                        Paya has no in-app purchases right now.
                        """)

                        sectionHeader("4. AI features")
                        bodyText("""
                        Paya has optional AI features, including the Daily health consultant. They send \
                        limited information to an AI service only after you tap Allow, as described in our \
                        Privacy Policy, and you can turn them off at any time. AI content is an estimate, \
                        can be wrong, and is not medical advice.
                        """)
                    }

                    Group {
                        sectionHeader("5. User data")
                        bodyText("""
                        You own all data you enter into Paya. We do not claim any rights to your \
                        personal data, workout logs, photos, or any other content you create.
                        """)

                        sectionHeader("6. Acceptable use")
                        bodyText("""
                        You agree not to reverse engineer, decompile, or disassemble the app, or \
                        use it in any way that violates applicable laws.
                        """)

                        sectionHeader("7. Disclaimer of warranties")
                        bodyText("""
                        Paya is provided "as is" without warranties of any kind. We do not guarantee \
                        that the app will be error-free, uninterrupted, or that fitness results will \
                        be achieved. Exercise data, calorie estimates, and AI suggestions are \
                        approximations and should not be relied upon as precise measurements.
                        """)

                        sectionHeader("8. Limitation of liability")
                        bodyText("""
                        To the maximum extent permitted by law, we shall not be liable for any \
                        indirect, incidental, or consequential damages arising from your use of the \
                        app, including but not limited to injury from exercise, dietary changes, or \
                        reliance on in-app suggestions.
                        """)

                        sectionHeader("9. Changes to terms")
                        bodyText("""
                        We may update these terms as the app evolves. Continued use after changes \
                        constitutes acceptance.
                        """)

                        sectionHeader("10. Contact")
                        bodyText("""
                        Questions about these terms: eminhuseyn313@gmail.com
                        """)
                    }
                }
                .padding()
            }
            .navigationTitle("Terms of service")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                }
            }
        }
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.pulse(size: 17, weight: .bold))
            .padding(.top, 8)
    }

    private func bodyText(_ text: String) -> some View {
        Text(text)
            .font(.pulse(.bodySm))
            .foregroundColor(Pulse.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
