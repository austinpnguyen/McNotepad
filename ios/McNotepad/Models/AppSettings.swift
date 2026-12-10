import SwiftUI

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

enum EditorFontOption: String, Codable, CaseIterable, Identifiable {
    case sfMono = "SF Mono"
    case sfPro = "SF Pro"
    case menlo = "Menlo"
    case newYork = "New York"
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
    case rail = "Compact Rail"
    case expanded = "Expanded List"
    case hidden = "Focus Mode"

    var id: String { rawValue }

    var width: CGFloat {
        switch self {
        case .rail: return 118
        case .expanded: return 240
        case .hidden: return 0
        }
    }

    var next: LeftRailMode {
        switch self {
        case .rail: return .expanded
        case .expanded: return .hidden
        case .hidden: return .rail
        }
    }
}

struct AppSettings: Codable, Equatable {
    var theme: AppThemeOption = .system
    var font: EditorFontOption = .sfMono
    var fontSize: Double = 15
    var zoomPercent: Int = 100
    var wordWrap: Bool = true
    var showStatusBar: Bool = true
    var showKeyboardToolbar: Bool = true
    var autoIndent: Bool = true
    var spellCheck: Bool = false
    var defaultRailMode: LeftRailMode = .rail

    var effectiveFontSize: CGFloat {
        let scaled = fontSize * (Double(zoomPercent) / 100.0)
        return CGFloat(min(max(scaled, 9.0), 48.0))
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
