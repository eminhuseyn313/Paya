import SwiftUI
import StoreKit

// MARK: - Settings: Paya Pro / subscription block
//
// Rows for the "Paya Pro" Settings section (the section header lives in SettingsView).
// Free: upgrade row, AI usage, Restore, Redeem code.
// Pro: plan name, renewal date, billing-problem banner, Manage subscription, AI usage, Restore.

struct SubscriptionSettingsRows: View {
    @Binding var showPaywall: Bool
    @State private var pm = PurchaseManager.shared
    @State private var quota = AIQuota.shared
    @State private var showManage = false
    @State private var showRedeem = false
    @State private var restoreMessage: String? = nil

    private var green: Color { Color(hex: "059669") }

    var body: some View {
        Group {
            if PurchaseManager.paidProEnabled {
                if pm.isPro { proRows } else { freeRows }
                aiUsageRow
                restoreRow
                if !pm.isPro { redeemRow }
            } else {
                aiUsageRow   // free launch: nothing to buy or restore
            }
        }
        .manageSubscriptionsSheet(isPresented: $showManage)
        .offerCodeRedemption(isPresented: $showRedeem) { _ in
            Task { await pm.refreshEntitlements() }
        }
        .onAppear { quota.reload() }
        .onChange(of: pm.purchaseState) { _, state in
            switch state {
            case .restored: restoreMessage = Tr.t("Paya Pro is back on this device.")
            case .nothingToRestore: restoreMessage = Tr.t("Nothing to restore. We didn't find a Paya Pro purchase on this Apple ID.")
            default: break
            }
        }
        .alert(restoreMessage ?? "", isPresented: Binding(
            get: { restoreMessage != nil },
            set: { if !$0 { restoreMessage = nil } }
        )) {
            Button(Tr.t("OK")) {}
        }
    }

    // MARK: Pro

    @ViewBuilder private var proRows: some View {
        HStack {
            SettingsIcon(icon: "star.fill", color: green)
            VStack(alignment: .leading, spacing: 2) {
                Text("Paya Pro")
                if let detail = planDetail {
                    Text(detail)
                        .font(.pulse(size: 13))
                        .foregroundColor(Pulse.textSecondary)
                }
            }
            Spacer()
            Text(pm.role == .admin ? Tr.t("Admin") : Tr.t("Active"))
                .font(.pulse(size: 13, weight: .bold))
                .foregroundColor(green)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(green.opacity(0.1))
                .clipShape(Capsule())
        }

        if pm.hasBillingIssue {
            Button { showManage = true } label: {
                HStack(spacing: 10) {
                    SettingsIcon(icon: "creditcard.trianglebadge.exclamationmark", color: Color(hex: "F59E0B"))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Tr.t("Update your payment method"))
                            .foregroundColor(.primary)
                        Text(Tr.t("Apple couldn't take the last payment. Pro stays on while they try again."))
                            .font(.pulse(size: 13))
                            .foregroundColor(Pulse.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(minHeight: 44)
            }
        }

        if pm.activePlan != .lifetime && pm.activePlan != nil {
            Button { showManage = true } label: {
                HStack {
                    SettingsIcon(icon: "gearshape.fill", color: .secondary)
                    Text(Tr.t("Manage subscription")).foregroundColor(.primary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.textTertiary)
                }
                .frame(minHeight: 44)
            }
        }
    }

    private var planDetail: String? {
        guard let plan = pm.activePlan else { return nil }
        switch plan {
        case .lifetime:
            return Tr.t("Lifetime. No renewal.")
        case .yearly, .monthly:
            var parts = [plan.displayName]
            if pm.isInTrial { parts.append(Tr.t("Free trial")) }
            if let d = pm.renewalDate {
                let date = d.formatted(date: .abbreviated, time: .omitted)
                parts.append(pm.willAutoRenew ? Tr.f("Renews %@", date) : Tr.f("Ends %@", date))
            }
            return parts.joined(separator: " · ")
        }
    }

    // MARK: Free

    @ViewBuilder private var freeRows: some View {
        Button { showPaywall = true } label: {
            HStack {
                SettingsIcon(icon: "star.fill", color: Color(hex: "8B5CF6"))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Upgrade to Paya Pro").foregroundColor(.primary)
                    Text(upgradeSubtitle)
                        .font(.pulse(size: 13))
                        .foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.pulse(size: 13, weight: .semibold))
                    .foregroundColor(Pulse.textTertiary)
            }
            .frame(minHeight: 44)
        }
    }

    /// Price comes from the store, never hard-coded. Shows the trial only when this Apple ID is eligible.
    private var upgradeSubtitle: String {
        if let y = pm.yearly {
            if let days = pm.trialDays {
                return Tr.f("%lld days free, then %@ per year", days, y.displayPrice)
            }
            return Tr.f("%@ per year", y.displayPrice)
        }
        return Tr.t("AI coach, deep analytics and the full weekly report")
    }

    // MARK: Shared rows

    private var aiUsageRow: some View {
        HStack {
            SettingsIcon(icon: "sparkles", color: Color(hex: "8B5CF6"))
            VStack(alignment: .leading, spacing: 2) {
                Text(Tr.t("AI coach messages"))
                Text(quota.usageText)
                    .font(.pulse(size: 13))
                    .foregroundColor(quota.isNearLimit || quota.isFull ? Pulse.criticalText : Pulse.textSecondary)
            }
            Spacer()
            ProgressView(value: Double(min(quota.used, quota.limit)), total: Double(max(quota.limit, 1)))
                .frame(width: 60)
                .tint(Color(hex: "8B5CF6"))
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    private var restoreRow: some View {
        Button {
            Task { await pm.restore() }
        } label: {
            HStack {
                SettingsIcon(icon: "arrow.clockwise", color: .secondary)
                Text(Tr.t("Restore purchases")).foregroundColor(.primary)
            }
            .frame(minHeight: 44)
        }
    }

    private var redeemRow: some View {
        Button { showRedeem = true } label: {
            HStack {
                SettingsIcon(icon: "giftcard.fill", color: .secondary)
                Text(Tr.t("Redeem code")).foregroundColor(.primary)
            }
            .frame(minHeight: 44)
        }
    }
}
