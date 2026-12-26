# Measured facts (build 48, from code; not from rendered screens)

Contrast (WCAG 2.x, AA needs 4.5:1 body text, 3:1 large/graphics). Canvas #0A0E1A, surface #141824.
- textPrimary 17-19:1, textSecondary (white 70%) 9:1, textTertiary (white 50%) 5.3:1 on canvas/surface.
- On a 12% tinted card: tertiary text 4.6-4.9:1 (only just passes), secondary 7.5-8.2:1.
- Metric colours as TEXT on a tinted card: ai/violet 4.5 (borderline), energy 5.4, vitals 5.2, hydration 5.2, critical 5.0, nutrition 8.0, recovery 7.7, positive 8.5.
- Anything below white 40% fails (white 35% = 3.2:1).

Text size (grep of Paya/*.swift): `.pulse(size: N)` uses: 8pt=147, 9pt=346, 10pt=318, 11pt=218, 12pt=245 (about 1,270 under 13pt).
System caption/caption2/footnote fonts: ~1,073 uses. Screens already raised to 13pt+ in build 46: Home, Train (3 files), Nutrition, Health, Progress, new kit.
Likely still small: ACWRCard, detail sheets, Settings, cards inside Health/Progress folds, SessionCelebrationView extras, widgets, watch.
Font scale: `Font.pulse(size:)` scales with Dynamic Type only partly (PulseFontScale in PulseDesignSystem.swift).
Rules: CLAUDE.md = 13pt+ text, 44pt+ targets, never lead with a negative number, no jargon.
