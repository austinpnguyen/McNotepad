import SwiftUI
import UIKit

enum AppThemeOption: String, Codable, CaseIterable, Identifiable {
    case system = "Use system setting"
    case light = "Light"
    case dark = "Dark"

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// Curated Apple Design Award-inspired accent personalities (defaults to Warm Amber like Apple Notes).
enum iOSAccentPalette: String, Codable, CaseIterable, Identifiable {
    case warmAmber = "Warm Amber"
    case cobalt = "Cobalt Ink"
    case crimson = "Editorial Crimson"
    case graphite = "Monochrome Ink"
    case system = "iOS Accent"

    var id: String { rawValue }

    var swiftUIColor: Color {
        switch self {
        case .warmAmber: return Color(red: 0.85, green: 0.47, blue: 0.02)
        case .cobalt: return Color(red: 0.15, green: 0.39, blue: 0.92)
        case .crimson: return Color(red: 0.76, green: 0.25, blue: 0.05)
        case .graphite: return Color(red: 0.35, green: 0.36, blue: 0.40)
        case .system: return Color.accentColor
        }
    }

    var uiColor: UIColor {
        switch self {
        case .warmAmber: return UIColor(red: 0.85, green: 0.47, blue: 0.02, alpha: 1.0)
        case .cobalt: return UIColor(red: 0.15, green: 0.39, blue: 0.92, alpha: 1.0)
        case .crimson: return UIColor(red: 0.76, green: 0.25, blue: 0.05, alpha: 1.0)
        case .graphite: return UIColor.secondaryLabel
        case .system: return UIColor.systemBlue
        }
    }
}

enum EditorFontOption: String, Codable, CaseIterable, Identifiable {
    case sfPro = "SF Pro"
    case newYork = "New York"
    case sfMono = "SF Mono"
    case menlo = "Menlo"
    case courierNew = "Courier New"

    var id: String { rawValue }

    func uiFont(size: CGFloat) -> UIFont {
        switch self {
        case .sfMono:
            return UIFont.monospacedSystemFont(ofSize: size, weight: .regular)
        case .sfPro:
            return UIFont.systemFont(ofSize: size, weight: .regular)
        case .menlo:
            return UIFont(name: "Menlo-Regular", size: size) ?? UIFont.monospacedSystemFont(ofSize: size, weight: .regular)
        case .newYork:
            if let desc = UIFontDescriptor.preferredFontDescriptor(withTextStyle: .body).withDesign(.serif) {
                return UIFont(descriptor: desc, size: size)
            }
            return UIFont.systemFont(ofSize: size)
        case .courierNew:
            return UIFont(name: "CourierNewPSMT", size: size) ?? UIFont.monospacedSystemFont(ofSize: size, weight: .regular)
        }
    }
}

enum LeftRailMode: String, Codable, CaseIterable, Identifiable {
    case rail = "Visible (Left Rail)"
    case hidden = "Hidden (Full Screen)"

    var id: String { rawValue }

    var width: CGFloat {
        switch self {
        case .rail: return 268
        case .hidden: return 0
        }
    }

    var toggled: LeftRailMode {
        self == .rail ? .hidden : .rail
    }
}

struct AppSettings: Codable, Equatable {
    var theme: AppThemeOption = .system
    var accentPalette: iOSAccentPalette = .warmAmber
    var font: EditorFontOption = .sfPro
    var fontSize: Double = 17
    var zoomPercent: Int = 100
    var wordWrap: Bool = true
    var showStatusBar: Bool = true
    var showLineNumbers: Bool = true
    var showKeyboardToolbar: Bool = true
    var autoIndent: Bool = true
    var spellCheck: Bool = false
    var defaultRailMode: LeftRailMode = .hidden

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        theme = try c.decodeIfPresent(AppThemeOption.self, forKey: .theme) ?? .system
        accentPalette = try c.decodeIfPresent(iOSAccentPalette.self, forKey: .accentPalette) ?? .warmAmber
        font = try c.decodeIfPresent(EditorFontOption.self, forKey: .font) ?? .sfPro
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize) ?? 17
        zoomPercent = try c.decodeIfPresent(Int.self, forKey: .zoomPercent) ?? 100
        wordWrap = try c.decodeIfPresent(Bool.self, forKey: .wordWrap) ?? true
        showStatusBar = try c.decodeIfPresent(Bool.self, forKey: .showStatusBar) ?? true
        showLineNumbers = try c.decodeIfPresent(Bool.self, forKey: .showLineNumbers) ?? true
        showKeyboardToolbar = try c.decodeIfPresent(Bool.self, forKey: .showKeyboardToolbar) ?? true
        autoIndent = try c.decodeIfPresent(Bool.self, forKey: .autoIndent) ?? true
        spellCheck = try c.decodeIfPresent(Bool.self, forKey: .spellCheck) ?? false
        defaultRailMode = try c.decodeIfPresent(LeftRailMode.self, forKey: .defaultRailMode) ?? .hidden
    }

    var effectiveFontSize: CGFloat {
        let scaled = fontSize * (Double(zoomPercent) / 100.0)
        return CGFloat(min(max(scaled, 10.0), 48.0))
    }

    mutating func zoomIn() {
        zoomPercent = min(zoomPercent + 10, 300)
    }

    mutating func zoomOut() {
        zoomPercent = max(zoomPercent - 10, 50)
    }

    mutating func resetZoom() {
        zoomPercent = 100
    }
}
