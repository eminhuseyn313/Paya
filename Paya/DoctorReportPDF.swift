import UIKit

// MARK: - Doctor Report PDF
//
// UIPrintPageRenderer handles pagination for us (a report can run past one
// page once flare dates/medications/correlations are listed out) — hand-
// rolling that math is a common source of clipped/overlapping text, so this
// leans on the same rendering path iOS itself uses for Print.

enum DoctorReportPDF {

    static func render(_ report: DoctorReport) -> Data {
        let formatter = UISimpleTextPrintFormatter(attributedText: attributedString(for: report))
        formatter.perPageContentInsets = UIEdgeInsets(top: 36, left: 36, bottom: 36, right: 36)

        let renderer = UIPrintPageRenderer()
        renderer.addPrintFormatter(formatter, startingAtPageAt: 0)

        let pageRect = CGRect(x: 0, y: 0, width: 612, height: 792) // US Letter, 72dpi
        renderer.setValue(pageRect, forKey: "paperRect")
        renderer.setValue(pageRect, forKey: "printableRect")

        let pdfData = NSMutableData()
        UIGraphicsBeginPDFContextToData(pdfData, pageRect, nil)
        for page in 0..<max(1, renderer.numberOfPages) {
            UIGraphicsBeginPDFPage()
            renderer.drawPage(at: page, in: UIGraphicsGetPDFContextBounds())
        }
        UIGraphicsEndPDFContext()

        return pdfData as Data
    }

    private static func attributedString(for report: DoctorReport) -> NSAttributedString {
        let text = NSMutableAttributedString()

        func append(_ string: String, font: UIFont, color: UIColor = .black, spacingAfter: CGFloat = 6) {
            let paragraph = NSMutableParagraphStyle()
            paragraph.paragraphSpacing = spacingAfter
            text.append(NSAttributedString(
                string: string + "\n",
                attributes: [.font: font, .foregroundColor: color, .paragraphStyle: paragraph]
            ))
        }

        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .medium

        append(Tr.t("Paya Health Summary"), font: .boldSystemFont(ofSize: 22), spacingAfter: 2)
        append(
            Tr.f("%@ — %@ to %@ (%lld days)", report.profileName, dateFormatter.string(from: report.periodStart), dateFormatter.string(from: .now), report.periodDays),
            font: .systemFont(ofSize: 12),
            color: .darkGray,
            spacingAfter: 18
        )

        // Jan 2 2027: flare section only for people with condition tracking on or flare days logged.
        if ConditionGate.isOnNow || report.flareDayCount > 0 {
            append(Tr.t("Flare Activity"), font: .boldSystemFont(ofSize: 16), spacingAfter: 4)
            append((report.flareDayCount == 1 ? Tr.t("1 flare day logged in this period.") : Tr.f("%lld flare days logged in this period.", report.flareDayCount)), font: .systemFont(ofSize: 13))
            if !report.flareDates.isEmpty {
                let dates = report.flareDates.map { dateFormatter.string(from: $0) }.joined(separator: ", ")
                append(dates, font: .systemFont(ofSize: 12), color: .darkGray, spacingAfter: 14)
            } else {
                append(" ", font: .systemFont(ofSize: 6), spacingAfter: 10)
            }
        }

        append(Tr.t("Sleep & Recovery"), font: .boldSystemFont(ofSize: 16), spacingAfter: 4)
        append(Tr.f("Average sleep: %@ — trend: %@", report.avgSleepHours.map { String(format: Tr.t("%.1fh/night"), $0) } ?? Tr.t("no data"), Tr.t(report.sleepTrend)), font: .systemFont(ofSize: 13))
        if let hrv = report.avgHRV {
            append(Tr.f("Average HRV: %.0fms", hrv), font: .systemFont(ofSize: 13))
        }
        if let rhr = report.avgRestingHR {
            append(Tr.f("Average resting heart rate: %.0f bpm", rhr), font: .systemFont(ofSize: 13), spacingAfter: 14)
        } else {
            append(" ", font: .systemFont(ofSize: 6), spacingAfter: 10)
        }

        append(Tr.t("Training Load"), font: .boldSystemFont(ofSize: 16), spacingAfter: 4)
        append(Tr.f("%lld completed sessions (%.1f/week average), %lldkg total volume lifted.", report.totalSessions, report.avgSessionsPerWeek, Int(report.totalVolumeKg)), font: .systemFont(ofSize: 13), spacingAfter: 14)

        if !report.medications.isEmpty {
            append(Tr.t("Medication Adherence"), font: .boldSystemFont(ofSize: 16), spacingAfter: 4)
            for med in report.medications {
                let line = med.dosesExpected > 0
                    ? Tr.f("%@ (%@, %@): %lld/%lld doses logged — %lld%%", med.name, med.dose, med.frequency, med.dosesTaken, med.dosesExpected, med.adherencePercent)
                    : Tr.f("%@ (%@, as needed): %lld doses logged", med.name, med.dose, med.dosesTaken)
                append(line, font: .systemFont(ofSize: 13))
            }
            append(" ", font: .systemFont(ofSize: 6), spacingAfter: 10)
        }

        if report.checkInCount > 0 {
            append(Tr.t("Self-Reported Wellness"), font: .boldSystemFont(ofSize: 16), spacingAfter: 4)
            append(Tr.f("%lld morning check-ins logged in this period.", report.checkInCount), font: .systemFont(ofSize: 13))
            if let energy = report.avgCheckInEnergy {
                append(Tr.f("Average self-reported energy: %.1f/3", energy), font: .systemFont(ofSize: 13))
            }
            if let soreness = report.avgCheckInSoreness {
                append(Tr.f("Average soreness: %.1f/5", soreness), font: .systemFont(ofSize: 13))
            }
            if !report.topBehaviors.isEmpty {
                let behaviors = report.topBehaviors.map { tag, count in
                    let label = BehaviorTags.tag(for: tag)?.label ?? tag
                    return "\(label) (\(count)x)"
                }.joined(separator: ", ")
                append(Tr.f("Most frequent behaviors tagged: %@", behaviors), font: .systemFont(ofSize: 12), color: .darkGray, spacingAfter: 14)
            } else {
                append(" ", font: .systemFont(ofSize: 6), spacingAfter: 10)
            }
        }

        if !report.topCorrelations.isEmpty {
            append(Tr.t("Patterns Observed in Self-Tracked Data"), font: .boldSystemFont(ofSize: 16), spacingAfter: 4)
            for insight in report.topCorrelations {
                append("• \(insight.text)", font: .systemFont(ofSize: 12), color: .darkGray)
            }
            append(" ", font: .systemFont(ofSize: 6), spacingAfter: 10)
        }

        if !report.patternFindings.isEmpty {
            append(Tr.t("Pattern findings"), font: .boldSystemFont(ofSize: 16), spacingAfter: 4)
            for line in report.patternFindings {
                append("• \(line)", font: .systemFont(ofSize: 12), color: .darkGray)
            }
            append(Tr.t("Pattern findings are associations in self-tracked data (FDR-controlled, with n and q shown), not proof of cause. They are offered for discussion, not as a diagnosis or a reason to change treatment."), font: .italicSystemFont(ofSize: 10), color: .gray, spacingAfter: 14)
        }

        append(
            Tr.t("Generated by Paya, a personal self-tracking app. All figures are self-reported or from consumer wearables (not clinical-grade instruments) and are provided for context, not diagnosis."),
            font: .italicSystemFont(ofSize: 10),
            color: .gray
        )

        return text
    }
}
