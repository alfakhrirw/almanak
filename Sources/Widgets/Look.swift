import AppIntents
import SwiftUI
import WidgetKit

enum WidgetStyle: String, AppEnum {
    case automatic, light, dark, color
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Style"
    static let caseDisplayRepresentations: [WidgetStyle: DisplayRepresentation] = [.automatic: "Automatic", .light: "Light", .dark: "Dark", .color: "Color"]
}

enum WidgetAccent: String, AppEnum {
    case clay, leaf, ocean, plum, graphite
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Color"
    static let caseDisplayRepresentations: [WidgetAccent: DisplayRepresentation] = [.clay: "Clay", .leaf: "Leaf", .ocean: "Ocean", .plum: "Plum", .graphite: "Graphite"]

    /// For light backgrounds, for dark ones, and as a background under white text. All reach 4.5:1.
    fileprivate var tones: (light: UInt32, dark: UInt32, fill: UInt32) {
        switch self {
        case .clay: (0xA93E1C, 0xFF9E7A, 0x93351A)
        case .leaf: (0x1F6B45, 0x7FD6A4, 0x1B5E3D)
        case .ocean: (0x0B5C8A, 0x7CC7F2, 0x0A5078)
        case .plum: (0x8A2C63, 0xF29AC8, 0x7A2657)
        case .graphite: (0x3A3A3C, 0xD1D1D6, 0x2C2C2E)
        }
    }
}

/// What someone can change with Edit Widget.
struct LookIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Look"
    static let description = IntentDescription("Choose how this widget looks.")

    @Parameter(title: "Style", default: .automatic) var style: WidgetStyle
    @Parameter(title: "Color", default: .clay) var accent: WidgetAccent
    @Parameter(title: "Show weather", default: true) var showsWeather: Bool

    init() {}
    init(style: WidgetStyle, accent: WidgetAccent) { self.style = style; self.accent = accent }
}

/// The colors a widget draws with, once its style and the device's appearance are known.
struct Palette {
    var style = WidgetStyle.automatic
    var tone = WidgetAccent.clay
    var isDark = false
    /// False when the system tints the widget, on the Lock Screen or a tinted Home Screen. Only opacity counts then.
    var isFullColor = true

    /// For the few words and marks that stand out.
    var accent: Color { !isFullColor || style == .color ? .primary : Color(hex: isDark ? tone.tones.dark : tone.tones.light) }
    /// Behind "today" and Join.
    var fill: Color { isFullColor ? accent : .primary.opacity(0.25) }
    var onFill: Color { !isFullColor ? .primary : style == .color ? Color(hex: tone.tones.fill) : isDark ? .black : .white }
    var problem: Color { isFullColor && style != .color ? .problem : .primary }
    var background: Color { style == .color ? Color(hex: tone.tones.fill) : isDark ? Color(hex: 0x1C1C1E) : .white }

    /// The shade for a busy day, 0 to 4, and a text color that stays readable on it.
    func heat(_ level: Int) -> (background: Color, text: Color) {
        guard isFullColor else { return (.primary.opacity([0, 0.1, 0.18, 0.28, 0.4][level]), .primary) }
        let shades = style == .color ? [0.08, 0.14, 0.22, 0.78, 1] : isDark ? [0.05, 0.19, 0.34, 0.48, 1] : [0.06, 0.18, 0.36, 0.58, 1]
        let inverts = style == .color ? level >= 3 : level == 4
        return (accent.opacity(shades[level]), inverts ? onFill : .primary)
    }
}

extension EnvironmentValues {
    @Entry var palette = Palette()
}

private extension Color {
    init(hex: UInt32) { self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
}

/// Gives a widget its background and colors.
struct Styled<Content: View>: View {
    @Environment(\.colorScheme) private var system
    @Environment(\.widgetRenderingMode) private var rendering
    let look: LookIntent
    @ViewBuilder let content: Content

    var body: some View {
        let scheme: ColorScheme = switch look.style {
        case .automatic: system
        case .light: .light
        case .dark, .color: .dark
        }
        let palette = Palette(style: look.style, tone: look.accent, isDark: scheme == .dark, isFullColor: rendering == .fullColor)
        content
            .foregroundStyle(.primary)
            .environment(\.palette, palette)
            .environment(\.colorScheme, rendering == .fullColor ? scheme : system)
            .containerBackground(palette.background, for: .widget)
    }
}
