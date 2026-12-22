import SwiftUI
import StoreKit

// MARK: - Paywall View
//
// Paya Pro: yearly (7-day free trial when eligible), monthly, lifetime.
// Honest and calm: no fake timers, no hard-coded prices (always `product.displayPrice`),
// the billed price is shown right next to the trial text, Restore / Terms / Privacy always visible.
//
// One hero action (the big button). Everything else is quiet text. All text 13pt+, all targets 44pt+.

struct PaywallView: View {

    @Environment(\.dismiss) private var dismiss
    @State private var pm = PurchaseManager.shared
    @State private var selected: PurchaseManager.Plan = .yearly
    @State private var restoreMessage: String? = nil
    @State private var showRedeemSheet = false
    @State private var promoCode: String = ""
    @State private var promoError: Bool = false
    @State private var showPromoField: Bool = false

    private static let privacyURL = URL(string: "https://eminhuseyn313.github.io/Paya/privacy.html")!
    private static let termsURL = URL(string: "https://eminhuseyn313.github.io/Paya/terms.html")!

    private let benefits: [(icon: String, text: String)] = [
        ("sparkles", Tr.t("Ask your AI coach about training, sleep and food.")),
        ("heart.text.square", Tr.t("See why recovery changes, not just the number.")),
        ("doc.richtext", Tr.t("Full weekly report and Month Wrapped.")),
        ("camera.fill", Tr.t("Doctor Report PDF and progress photos.")),
        ("applewatch", Tr.t("Logging, Apple Watch and safety alerts stay free.")),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    header
                    benefitList
                    planPicker
                    heroButton
                    disclosure
                    statusMessages
                    footerLinks
                    #if DEBUG
                    promoSection
                    #endif
                }
                .padding(.bottom, 32)
            }
            .background(Pulse.canvasFallback)
            .preferredColorScheme(.dark)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.pulse(size: 24))
                            .foregroundColor(Pulse.textTertiary)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel(Tr.t("Close"))
                }
            }
            .alert(restoreMessage ?? "", isPresented: Binding(
                get: { restoreMessage != nil },
                set: { if !$0 { restoreMessage = nil } }
            )) {
                Button(Tr.t("OK")) {
                    if pm.isPro { dismiss() }
                }
            }
            .offerCodeRedemption(isPresented: $showRedeemSheet) { _ in
                Task { await pm.refreshEntitlements() }
            }
            .onChange(of: pm.purchaseState) { _, newState in
                switch newState {
                case .purchased:
                    dismiss()
                case .restored:
                    restoreMessage = Tr.t("Paya Pro is back on this device.")
                case .nothingToRestore:
                    restoreMessage = Tr.t("Nothing to restore. We didn't find a Paya Pro purchase on this Apple ID.")
                default:
                    break
                }
            }
            .task {
                // Clear a finished state from an earlier visit so it can't pop up again.
                switch pm.purchaseState {
                case .purchased, .restored, .nothingToRestore, .failed: pm.purchaseState = .idle
                default: break
                }
                if pm.products.isEmpty { await pm.loadProducts() }
            }
        }
    }

    // MARK: Pieces

    private var header: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Pulse.positive, Pulse.recovery],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 64, height: 64)
                Image(systemName: "star.fill")
                    .font(.pulse(size: 26, weight: .semibold))
                    .foregroundColor(.white)
            }
            .padding(.top, 8)
            .accessibilityHidden(true)

            Text(Tr.t("Train smarter with your own data"))
                .font(.pulse(size: 26, weight: .bold))
                .foregroundColor(Pulse.textPrimary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24)
        }
        .padding(.bottom, 20)
    }

    private var benefitList: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(benefits.enumerated()), id: \.offset) { _, b in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: b.icon)
                        .font(.pulse(size: 16, weight: .semibold))
                        .foregroundColor(Pulse.positive)
                        .frame(width: 24)
                    Text(b.text)
                        .font(.pulse(size: 15))
                        .foregroundColor(Pulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Pulse.surfaceFallback)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 16)
    }

    @ViewBuilder private var planPicker: some View {
        VStack(spacing: 10) {
            if pm.products.isEmpty {
                if case .failed(let msg) = pm.purchaseState {
                    Text(msg)
                        .font(.pulse(size: 13))
                        .foregroundColor(Pulse.textSecondary)
                        .multilineTextAlignment(.center)
                    Button(Tr.t("Try again")) { Task { await pm.loadProducts() } }
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.aiText)
                        .frame(minHeight: 44)
                } else {
                    ProgressView().frame(minHeight: 44)
                }
            } else {
                if let y = pm.yearly {
                    planRow(plan: .yearly, product: y,
                            title: Tr.t("Yearly"),
                            detail: yearlyDetail(y),
                            badge: yearlyBadge)
                }
                if let m = pm.monthly {
                    planRow(plan: .monthly, product: m,
                            title: Tr.t("Monthly"),
                            detail: Tr.f("%@ per month", m.displayPrice),
                            badge: nil)
                }
                if let l = pm.lifetime {
                    lifetimeLink(l)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
    }

    private func yearlyDetail(_ y: Product) -> String {
        let perMonth = (y.price / 12).formatted(y.priceFormatStyle)
        return Tr.f("%@ per year · about %@ per month", y.displayPrice, perMonth)
    }

    private var yearlyBadge: String? {
        if let pct = pm.yearlySavingsPercent { return Tr.f("Save %lld%%", pct) }
        return Tr.t("Best value")
    }

    private func planRow(plan: PurchaseManager.Plan, product: Product, title: String, detail: String, badge: String?) -> some View {
        let isSel = selected == plan
        return Button {
            selected = plan
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isSel ? "checkmark.circle.fill" : "circle")
                    .font(.pulse(size: 22))
                    .foregroundColor(isSel ? Pulse.positive : Pulse.textTertiary)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(title)
                            .font(.pulse(size: 17, weight: .semibold))
                            .foregroundColor(Pulse.textPrimary)
                        if let badge {
                            Text(badge)
                                .font(.pulse(size: 13, weight: .bold))
                                .foregroundColor(Pulse.onFill)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Pulse.positive)
                                .clipShape(Capsule())
                        }
                    }
                    Text(detail)
                        .font(.pulse(size: 13))
                        .foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .background(Pulse.surfaceFallback)
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(isSel ? Pulse.positive : Color.white.opacity(0.08), lineWidth: isSel ? 2 : 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 14))

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSel ? .isSelected : [])
    }

    /// Lifetime is a quiet link, not a card.
    private func lifetimeLink(_ l: Product) -> some View {
        Button {
            selected = .lifetime
        } label: {
            HStack(spacing: 6) {
                if selected == .lifetime {
                    Image(systemName: "checkmark.circle.fill").foregroundColor(Pulse.positive)
                }
                Text(Tr.f("Or pay once: %@ for lifetime", l.displayPrice))
                    .font(.pulse(size: 15, weight: selected == .lifetime ? .semibold : .regular))
                    .foregroundColor(selected == .lifetime ? Pulse.textPrimary : Pulse.textSecondary)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.plain)
    }

    private var selectedProduct: Product? { pm.product(for: selected) }

    private var heroTitle: String {
        if selected == .yearly, pm.trialDays != nil { return Tr.t("Start free trial") }
        return Tr.t("Continue")
    }

    private var heroButton: some View {
        Button {
            Task { await pm.purchase(selected) }
        } label: {
            Group {
                if pm.purchaseState == .purchasing {
                    ProgressView().tint(Pulse.onFill)
                } else {
                    Text(heroTitle)
                        .font(.pulse(size: 18, weight: .bold))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .foregroundColor(Pulse.onFill)
            .background(
                LinearGradient(colors: [Pulse.positive, Pulse.recovery],
                               startPoint: .leading, endPoint: .trailing)
            )
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .disabled(pm.purchaseState == .purchasing || selectedProduct == nil)
        .opacity(selectedProduct == nil ? 0.5 : 1)
        .padding(.horizontal, 16)
        .padding(.top, 16)
    }

    /// Billed price first (as prominent as the trial), then the required auto-renew terms.
    @ViewBuilder private var disclosure: some View {
        if let p = selectedProduct {
            VStack(spacing: 8) {
                Text(priceLine(for: p))
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                if selected != .lifetime {
                    Text(Tr.t("Cancel any time in Settings > Apple ID > Subscriptions. Payment is charged to your Apple ID and renews automatically unless cancelled at least 24 hours before the period ends."))
                        .font(.pulse(size: 13))
                        .foregroundColor(Pulse.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(Tr.t("One payment. No renewal. Payment is charged to your Apple ID."))
                        .font(.pulse(size: 13))
                        .foregroundColor(Pulse.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 6) {
                    Image(systemName: "lock.shield.fill").foregroundColor(Pulse.positive)
                    Text(Tr.t("Your data is never sold."))
                        .foregroundColor(Pulse.textSecondary)
                }
                .font(.pulse(size: 13))
                .padding(.top, 2)
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
        }
    }

    private func priceLine(for p: Product) -> String {
        switch selected {
        case .yearly:
            if let days = pm.trialDays {
                return Tr.f("%lld days free, then %@ per year.", days, p.displayPrice)
            }
            return Tr.f("%@ per year.", p.displayPrice)
        case .monthly:
            return Tr.f("%@ per month.", p.displayPrice)
        case .lifetime:
            return Tr.f("One payment of %@.", p.displayPrice)
        }
    }

    @ViewBuilder private var statusMessages: some View {
        if case .failed(let message) = pm.purchaseState, !pm.products.isEmpty {
            Text(message)
                .font(.pulse(size: 13))
                .foregroundColor(Pulse.criticalText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
                .padding(.top, 10)
        } else if pm.purchaseState == .pending {
            Text(Tr.t("Waiting for approval. Paya Pro turns on as soon as it is approved."))
                .font(.pulse(size: 13))
                .foregroundColor(Pulse.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
                .padding(.top, 10)
        }
    }

    private var footerLinks: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                footerButton(Tr.t("Restore purchases")) { Task { await pm.restore() } }
                footerButton(Tr.t("Redeem code")) { showRedeemSheet = true }
            }
            HStack(spacing: 0) {
                footerLink(Tr.t("Terms"), url: Self.termsURL)
                footerLink(Tr.t("Privacy"), url: Self.privacyURL)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private func footerButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.pulse(size: 14, weight: .medium))
                .foregroundColor(Pulse.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.plain)
    }

    private func footerLink(_ title: String, url: URL) -> some View {
        Link(destination: url) {
            Text(title)
                .font(.pulse(size: 14, weight: .medium))
                .foregroundColor(Pulse.textSecondary)
                .underline()
                .frame(maxWidth: .infinity, minHeight: 44)
        }
    }

    #if DEBUG
    @ViewBuilder private var promoSection: some View {
        VStack(spacing: 8) {
            footerButton("Promo code (debug)") { withAnimation { showPromoField.toggle() } }
            if showPromoField {
                HStack(spacing: 8) {
                    TextField("Enter promo code", text: $promoCode)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(.pulse(size: 15))
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .background(Pulse.surfaceElevatedFallback)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    Button {
                        if pm.redeemPromoCode(promoCode) { promoError = false } else { promoError = true; promoCode = "" }
                    } label: {
                        Text("Redeem")
                            .font(.pulse(size: 14, weight: .bold))
                            .foregroundColor(Pulse.onFill)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(Pulse.ai)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .disabled(promoCode.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .padding(.horizontal, 16)
                if promoError {
                    Text("Invalid promo code").font(.pulse(size: 13)).foregroundColor(Pulse.criticalText)
                }
            }
        }
    }
    #endif
}
