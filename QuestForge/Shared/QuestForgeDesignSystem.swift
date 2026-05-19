import SwiftUI

enum QuestForgeAppearanceStorage {
    static let textScaleKey = "questforge.appearance.textScale"
    static let fontPresetKey = "questforge.appearance.fontPreset"
    static let densityKey = "questforge.appearance.density"
}

enum QuestForgeFontPreset: String, CaseIterable, Identifiable {
    case rounded
    case serif
    case monospaced

    var id: String { rawValue }

    var label: String {
        switch self {
        case .rounded:
            return "Rounded"
        case .serif:
            return "Serif"
        case .monospaced:
            return "Monospaced"
        }
    }

    var design: Font.Design {
        switch self {
        case .rounded:
            return .rounded
        case .serif:
            return .serif
        case .monospaced:
            return .monospaced
        }
    }
}

enum QuestForgeDensity: String, CaseIterable, Identifiable {
    case compact
    case normal

    var id: String { rawValue }

    var label: String {
        switch self {
        case .compact:
            return "Compact"
        case .normal:
            return "Normal"
        }
    }

    var spacingMultiplier: CGFloat {
        switch self {
        case .compact:
            return 0.88
        case .normal:
            return 1
        }
    }
}

enum QuestForgeTextRole {
    case hero
    case title
    case section
    case body
    case callout
    case chip
    case meta
}

@Observable
final class QuestForgeAppearanceSettings {
    var textScale: Double {
        didSet {
            let clamped = Self.clamp(textScale)
            if textScale != clamped {
                textScale = clamped
                return
            }
            UserDefaults.standard.set(textScale, forKey: QuestForgeAppearanceStorage.textScaleKey)
        }
    }

    var fontPreset: QuestForgeFontPreset {
        didSet {
            UserDefaults.standard.set(fontPreset.rawValue, forKey: QuestForgeAppearanceStorage.fontPresetKey)
        }
    }

    var density: QuestForgeDensity {
        didSet {
            UserDefaults.standard.set(density.rawValue, forKey: QuestForgeAppearanceStorage.densityKey)
        }
    }

    init(
        textScale: Double = 1.0,
        fontPreset: QuestForgeFontPreset = .rounded,
        density: QuestForgeDensity = .normal
    ) {
        self.textScale = Self.clamp(textScale)
        self.fontPreset = fontPreset
        self.density = density
    }

    static func load() -> QuestForgeAppearanceSettings {
        let defaults = UserDefaults.standard
        let storedScale = defaults.object(forKey: QuestForgeAppearanceStorage.textScaleKey) as? Double ?? 1.0
        let storedFont = QuestForgeFontPreset(rawValue: defaults.string(forKey: QuestForgeAppearanceStorage.fontPresetKey) ?? "") ?? .rounded
        let storedDensity = QuestForgeDensity(rawValue: defaults.string(forKey: QuestForgeAppearanceStorage.densityKey) ?? "") ?? .normal

        return QuestForgeAppearanceSettings(
            textScale: storedScale,
            fontPreset: storedFont,
            density: storedDensity
        )
    }

    var dynamicTypeSize: DynamicTypeSize {
        switch textScale {
        case ..<0.95:
            return .small
        case ..<1.05:
            return .medium
        case ..<1.15:
            return .large
        default:
            return .xLarge
        }
    }

    func spacing(_ base: CGFloat) -> CGFloat {
        base * density.spacingMultiplier
    }

    func font(for role: QuestForgeTextRole) -> Font {
        let design = fontPreset.design

        switch role {
        case .hero:
            return .system(.largeTitle, design: design, weight: .black)
        case .title:
            return .system(.title2, design: design, weight: .bold)
        case .section:
            return .system(.headline, design: design, weight: .bold)
        case .body:
            return .system(.body, design: design)
        case .callout:
            return .system(.callout, design: design, weight: .semibold)
        case .chip:
            return .system(.caption, design: design, weight: .bold)
        case .meta:
            return .system(.caption, design: design, weight: .medium)
        }
    }

    private static func clamp(_ scale: Double) -> Double {
        min(max(scale, 0.9), 1.2)
    }
}

enum QuestForgePalette {
    static let backgroundTop = Color(red: 0.07, green: 0.10, blue: 0.16)
    static let backgroundBottom = Color(red: 0.13, green: 0.17, blue: 0.24)
    static let panel = Color(red: 0.11, green: 0.14, blue: 0.22)
    static let panelRaised = Color(red: 0.16, green: 0.20, blue: 0.30)
    static let surface = Color.white.opacity(0.08)
    static let border = Color.white.opacity(0.12)
    static let glow = Color(red: 0.38, green: 0.73, blue: 0.98)
    static let accent = Color(red: 0.42, green: 0.82, blue: 0.68)
    static let gold = Color(red: 0.97, green: 0.79, blue: 0.38)
    static let warning = Color(red: 0.98, green: 0.54, blue: 0.25)
    static let danger = Color(red: 0.93, green: 0.35, blue: 0.34)
    static let success = Color(red: 0.45, green: 0.82, blue: 0.46)
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.72)
    static let textMuted = Color.white.opacity(0.5)
}

enum QuestForgeSpacing {
    static let xSmall: CGFloat = 6
    static let small: CGFloat = 10
    static let medium: CGFloat = 16
    static let large: CGFloat = 22
    static let xLarge: CGFloat = 28
}

enum QuestForgeRadius {
    static let chip: CGFloat = 10
    static let card: CGFloat = 20
    static let panel: CGFloat = 24
}

enum QuestForgeScreenLayout {
    static func rowInsets(
        using appearance: QuestForgeAppearanceSettings,
        top: CGFloat = 6,
        bottom: CGFloat = 6
    ) -> EdgeInsets {
        EdgeInsets(
            top: top,
            leading: appearance.spacing(QuestForgeSpacing.large),
            bottom: bottom,
            trailing: appearance.spacing(QuestForgeSpacing.large)
        )
    }

    static func sectionHeaderInsets(
        using appearance: QuestForgeAppearanceSettings,
        top: CGFloat = 12,
        bottom: CGFloat = 6
    ) -> EdgeInsets {
        EdgeInsets(
            top: top,
            leading: appearance.spacing(QuestForgeSpacing.large) + 2,
            bottom: bottom,
            trailing: appearance.spacing(QuestForgeSpacing.large) + 2
        )
    }
}

enum QuestForgeTypography {
    static func hero(using appearance: QuestForgeAppearanceSettings) -> Font {
        appearance.font(for: .hero)
    }

    static func title(using appearance: QuestForgeAppearanceSettings) -> Font {
        appearance.font(for: .title)
    }

    static func section(using appearance: QuestForgeAppearanceSettings) -> Font {
        appearance.font(for: .section)
    }

    static func body(using appearance: QuestForgeAppearanceSettings) -> Font {
        appearance.font(for: .body)
    }

    static func callout(using appearance: QuestForgeAppearanceSettings) -> Font {
        appearance.font(for: .callout)
    }

    static func chip(using appearance: QuestForgeAppearanceSettings) -> Font {
        appearance.font(for: .chip)
    }

    static func meta(using appearance: QuestForgeAppearanceSettings) -> Font {
        appearance.font(for: .meta)
    }
}

struct QuestForgeBackground: View {
    var body: some View {
        LinearGradient(
            colors: [QuestForgePalette.backgroundTop, QuestForgePalette.backgroundBottom],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .overlay(alignment: .topTrailing) {
            Circle()
                .fill(QuestForgePalette.glow.opacity(0.18))
                .frame(width: 220, height: 220)
                .blur(radius: 20)
                .offset(x: 70, y: -30)
        }
        .overlay(alignment: .bottomLeading) {
            Circle()
                .fill(QuestForgePalette.gold.opacity(0.12))
                .frame(width: 180, height: 180)
                .blur(radius: 18)
                .offset(x: -70, y: 50)
        }
        .ignoresSafeArea()
    }
}

struct QuestForgeCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: QuestForgeRadius.card, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [QuestForgePalette.panelRaised, QuestForgePalette.panel],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay {
                RoundedRectangle(cornerRadius: QuestForgeRadius.card, style: .continuous)
                    .stroke(QuestForgePalette.border, lineWidth: 1)
            }
            .shadow(color: Color.black.opacity(0.22), radius: 16, x: 0, y: 10)
    }
}

struct QuestForgeDarkListModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .listStyle(.plain)
            .environment(\.colorScheme, .dark)
            .scrollContentBackground(.hidden)
            .background(Color.clear)
            .foregroundStyle(QuestForgePalette.textPrimary)
            .tint(QuestForgePalette.accent)
    }
}

extension View {
    func questForgeCardStyle() -> some View {
        modifier(QuestForgeCardModifier())
    }

    func questForgeDarkListStyle() -> some View {
        modifier(QuestForgeDarkListModifier())
    }
}
