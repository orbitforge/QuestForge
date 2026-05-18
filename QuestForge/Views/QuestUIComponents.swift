import SwiftUI

struct QuestHeaderView: View {
    @Environment(QuestForgeAppearanceSettings.self) private var appearance
    let dailyXP: Int
    let activeCount: Int
    let overdueCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.medium)) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top) {
                    questTitle

                    Spacer()

                    dailyXPBadge(alignment: .trailing)
                }

                VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.small)) {
                    questTitle

                    dailyXPBadge(alignment: .leading)
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: appearance.spacing(QuestForgeSpacing.small)) {
                    questBadges
                }

                VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
                    questBadges
                }
            }
        }
        .padding(appearance.spacing(QuestForgeSpacing.large))
        .questForgeCardStyle()
    }

    private var questTitle: some View {
        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
            Text("QuestForge")
                .font(QuestForgeTypography.meta(using: appearance))
                .foregroundStyle(QuestForgePalette.gold)
                .textCase(.uppercase)
            Text("Active Campaign")
                .font(QuestForgeTypography.hero(using: appearance))
                .foregroundStyle(QuestForgePalette.textPrimary)
                .lineLimit(2)
                .minimumScaleFactor(0.82)
        }
    }

    private var questBadges: some View {
        Group {
            QuestBadgeView(title: "\(activeCount) Active", tint: QuestForgePalette.accent, systemImage: "sparkles")
            if overdueCount > 0 {
                QuestBadgeView(title: "\(overdueCount) Overdue", tint: QuestForgePalette.danger, systemImage: "flame.fill")
            } else {
                QuestBadgeView(title: "On Track", tint: QuestForgePalette.glow, systemImage: "shield.lefthalf.filled")
            }
        }
    }

    private func dailyXPBadge(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 4) {
            Text("Daily XP")
                .font(QuestForgeTypography.meta(using: appearance))
                .foregroundStyle(QuestForgePalette.textMuted)
            Text("\(dailyXP)")
                .font(.system(.title2, design: appearance.fontPreset.design, weight: .black))
                .foregroundStyle(QuestForgePalette.gold)
        }
    }
}

struct QuestSectionHeaderView: View {
    @Environment(QuestForgeAppearanceSettings.self) private var appearance
    let title: String
    let subtitle: String?
    let accent: Color

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                sectionTitle

                Spacer()

                accentRule
            }

            VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
                sectionTitle
                accentRule
            }
        }
        .padding(.horizontal, 2)
    }

    private var sectionTitle: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(QuestForgeTypography.title(using: appearance))
                .foregroundStyle(QuestForgePalette.textPrimary)
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(QuestForgeTypography.meta(using: appearance))
                    .foregroundStyle(QuestForgePalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var accentRule: some View {
        Capsule()
            .fill(accent)
            .frame(width: 34, height: 8)
    }
}

struct QuestToolbarView: View {
    @Environment(QuestForgeAppearanceSettings.self) private var appearance
    let categories: [String]
    @Binding var selectedCategory: String
    @Binding var sortOrder: QuestListView.SortType

    var body: some View {
        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.medium)) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: appearance.spacing(QuestForgeSpacing.small)) {
                    ForEach(categories, id: \.self) { category in
                        Button {
                            selectedCategory = category
                        } label: {
                            QuestTagChip(
                                title: category,
                                tint: category == selectedCategory ? QuestForgePalette.gold : QuestForgePalette.surface,
                                foreground: category == selectedCategory ? QuestForgePalette.backgroundTop : QuestForgePalette.textSecondary,
                                systemImage: category == "All" ? "square.grid.2x2.fill" : nil
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Menu {
                Picker("Sort", selection: $sortOrder) {
                    ForEach(QuestListView.SortType.allCases, id: \.self) { sort in
                        Text(sort.rawValue).tag(sort)
                    }
                }
            } label: {
                HStack(spacing: QuestForgeSpacing.small) {
                    Image(systemName: "arrow.up.arrow.down.circle.fill")
                    Text("Sort by \(sortOrder.rawValue)")
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.caption.bold())
                }
                .font(QuestForgeTypography.callout(using: appearance))
                .foregroundStyle(QuestForgePalette.textPrimary)
                .padding(.horizontal, appearance.spacing(QuestForgeSpacing.medium))
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: QuestForgeRadius.chip, style: .continuous)
                        .fill(QuestForgePalette.surface)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: QuestForgeRadius.chip, style: .continuous)
                        .stroke(QuestForgePalette.border, lineWidth: 1)
                }
            }
        }
        .padding(appearance.spacing(QuestForgeSpacing.medium))
        .questForgeCardStyle()
    }
}

struct QuestCardView: View {
    @Environment(QuestForgeAppearanceSettings.self) private var appearance
    let quest: Quest
    let isDimmed: Bool

    private var objectiveSummary: (completed: Int, total: Int) {
        let objectives = quest.decodedObjectives
        return (objectives.filter(\.completed).count, objectives.count)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.medium)) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: appearance.spacing(QuestForgeSpacing.medium)) {
                    questTitleBlock

                    Spacer(minLength: 0)

                    QuestPriorityBadge(priority: quest.priority)
                }

                VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.small)) {
                    questTitleBlock

                    QuestPriorityBadge(priority: quest.priority)
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
                    questMetadataBadges
                    Spacer(minLength: 0)
                    QuestStatusBadge(status: quest.status)
                }

                VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
                            questMetadataBadges
                        }

                        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
                            questMetadataBadges
                        }
                    }

                    QuestStatusBadge(status: quest.status)
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack {
                    dueDateLabel

                    Spacer()

                    objectiveSummaryLabel
                }

                VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
                    dueDateLabel

                    objectiveSummaryLabel
                }
            }

            QuestProgressBar(
                progress: objectiveSummary.total == 0 ? nil : Double(objectiveSummary.completed) / Double(objectiveSummary.total),
                tint: progressTint
            )
        }
        .padding(appearance.spacing(QuestForgeSpacing.medium))
        .questForgeCardStyle()
        .opacity(isDimmed ? 0.72 : 1)
    }

    private var progressTint: Color {
        if quest.status == .overdue {
            return QuestForgePalette.danger
        }
        return objectiveSummary.completed == objectiveSummary.total && objectiveSummary.total > 0
            ? QuestForgePalette.success
            : QuestForgePalette.accent
    }

    private var questTitleBlock: some View {
        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
            Text(quest.title)
                .font(QuestForgeTypography.title(using: appearance))
                .foregroundStyle(QuestForgePalette.textPrimary)
                .lineLimit(2)
                .minimumScaleFactor(0.9)

            if !quest.questDescription.isEmpty {
                Text(quest.questDescription)
                    .font(QuestForgeTypography.meta(using: appearance))
                    .foregroundStyle(QuestForgePalette.textSecondary)
                    .lineLimit(2)
            }
        }
    }

    private var questMetadataBadges: some View {
        Group {
            QuestTagChip(title: quest.category.isEmpty ? "Uncategorized" : quest.category, tint: QuestForgePalette.glow.opacity(0.22), foreground: QuestForgePalette.textPrimary)
            QuestDifficultyBadge(difficulty: quest.difficulty)
            if let recurringRule = quest.recurringRule {
                QuestRecurrenceBadge(rule: recurringRule)
            }
        }
    }

    private var dueDateLabel: some View {
        Group {
            if let dueDate = quest.dueAt ?? quest.dueDate {
                Label {
                    Text(
                        dueDate.formatted(
                            date: .abbreviated,
                            time: quest.hasDueTime ? .shortened : .omitted
                        )
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                } icon: {
                    Image(systemName: quest.status == .overdue ? "flame.fill" : "calendar")
                }
                .font(QuestForgeTypography.meta(using: appearance))
                .foregroundStyle(quest.status == .overdue ? QuestForgePalette.danger : QuestForgePalette.textSecondary)
            } else {
                Text("No deadline")
                    .font(QuestForgeTypography.meta(using: appearance))
                    .foregroundStyle(QuestForgePalette.textMuted)
            }
        }
    }

    private var objectiveSummaryLabel: some View {
        Group {
            if objectiveSummary.total > 0 {
                Text("\(objectiveSummary.completed)/\(objectiveSummary.total) objectives")
                    .font(QuestForgeTypography.meta(using: appearance))
                    .foregroundStyle(QuestForgePalette.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
    }
}

struct QuestTagChip: View {
    @Environment(QuestForgeAppearanceSettings.self) private var appearance
    let title: String
    let tint: Color
    let foreground: Color
    var systemImage: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 10, weight: .bold))
            }
            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .truncationMode(.tail)
        }
        .font(QuestForgeTypography.chip(using: appearance))
        .foregroundStyle(foreground)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            Capsule(style: .continuous)
                .fill(tint)
        )
    }
}

struct QuestBadgeView: View {
    @Environment(QuestForgeAppearanceSettings.self) private var appearance
    let title: String
    let tint: Color
    let systemImage: String

    var body: some View {
        Label {
            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .truncationMode(.tail)
        } icon: {
            Image(systemName: systemImage)
        }
            .font(QuestForgeTypography.chip(using: appearance))
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                Capsule(style: .continuous)
                    .fill(tint.opacity(0.14))
            )
            .overlay {
                Capsule(style: .continuous)
                    .stroke(tint.opacity(0.3), lineWidth: 1)
            }
    }
}

struct QuestProgressBar: View {
    @Environment(QuestForgeAppearanceSettings.self) private var appearance
    let progress: Double?
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let progress {
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule(style: .continuous)
                            .fill(QuestForgePalette.surface)
                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [tint.opacity(0.9), tint],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(geometry.size.width * progress, 12))
                    }
                }
                .frame(height: 10)
            } else {
                Text("No objectives set")
                    .font(QuestForgeTypography.meta(using: appearance))
                    .foregroundStyle(QuestForgePalette.textMuted)
            }
        }
    }
}

struct FloatingActionButtonLabel: View {
    var accessibilityLabel: String = "Create Quest"

    var body: some View {
        Image(systemName: "plus")
            .font(.system(size: 20, weight: .black))
            .foregroundStyle(QuestForgePalette.backgroundTop)
            .frame(width: 58, height: 58)
            .background(
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [QuestForgePalette.gold, QuestForgePalette.warning],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay {
                Circle()
                    .stroke(Color.white.opacity(0.35), lineWidth: 1)
            }
            .shadow(color: QuestForgePalette.warning.opacity(0.35), radius: 16, x: 0, y: 12)
            .accessibilityLabel(accessibilityLabel)
    }
}

struct QuestPriorityBadge: View {
    let priority: Priority

    var body: some View {
        QuestBadgeView(title: priority.label, tint: color, systemImage: "flag.fill")
    }

    private var color: Color {
        switch priority {
        case .low:
            return QuestForgePalette.textMuted
        case .medium:
            return QuestForgePalette.glow
        case .high:
            return QuestForgePalette.warning
        case .critical:
            return QuestForgePalette.danger
        }
    }
}

struct QuestDifficultyBadge: View {
    let difficulty: DifficultyTier

    var body: some View {
        QuestBadgeView(title: difficulty.label, tint: color, systemImage: "shield.fill")
    }

    private var color: Color {
        switch difficulty {
        case .trivial, .easy:
            return QuestForgePalette.accent
        case .medium, .hard:
            return QuestForgePalette.glow
        case .expert, .master:
            return QuestForgePalette.warning
        case .legendary:
            return QuestForgePalette.gold
        }
    }
}

struct QuestStatusBadge: View {
    let status: QuestStatus

    var body: some View {
        QuestBadgeView(title: label, tint: color, systemImage: icon)
    }

    private var label: String {
        switch status {
        case .active:
            return "Active"
        case .completed:
            return "Complete"
        case .overdue:
            return "Overdue"
        case .dormant:
            return "Dormant"
        case .retired:
            return "Retired"
        case .snoozed:
            return "Snoozed"
        }
    }

    private var icon: String {
        switch status {
        case .active:
            return "sparkles"
        case .completed:
            return "checkmark.seal.fill"
        case .overdue:
            return "flame.fill"
        case .dormant:
            return "moon.zzz.fill"
        case .retired:
            return "archivebox.fill"
        case .snoozed:
            return "zzz"
        }
    }

    private var color: Color {
        switch status {
        case .active:
            return QuestForgePalette.accent
        case .completed:
            return QuestForgePalette.success
        case .overdue:
            return QuestForgePalette.danger
        case .dormant:
            return QuestForgePalette.warning
        case .retired, .snoozed:
            return QuestForgePalette.textMuted
        }
    }
}

struct QuestRecurrenceBadge: View {
    let rule: RecurrenceRule

    var body: some View {
        QuestBadgeView(
            title: badgeTitle,
            tint: QuestForgePalette.gold,
            systemImage: "repeat"
        )
        .accessibilityLabel(rule.summary)
    }

    private var badgeTitle: String {
        switch rule.type {
        case .daily:
            return rule.normalizedInterval == 1 ? "Daily" : "Every \(rule.normalizedInterval)d"
        case .weekly:
            return rule.normalizedInterval == 1 ? "Weekly" : "Every \(rule.normalizedInterval)w"
        case .monthly:
            return rule.normalizedInterval == 1 ? "Monthly" : "Every \(rule.normalizedInterval)m"
        }
    }
}
