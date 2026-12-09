import CoreText
import SwiftUI

enum SettingsTypeface {
    static func register() {
        let paths = Bundle.main.urls(forResourcesWithExtension: "otf", subdirectory: "Fonts") ?? []
        for url in paths { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) }
    }

    static func font(_ language: AppLanguage, size: CGFloat, strong: Bool = false) -> Font {
        Font(nsFont(language, size: size, strong: strong))
    }

    static func nsFont(_ language: AppLanguage, size: CGFloat, strong: Bool = false) -> NSFont {
        let regular: String
        switch language {
        case .english: regular = "IBMPlexSans"
        case .korean: regular = "IBMPlexSansKR"
        case .japanese: regular = "IBMPlexSansJP"
        }
        let name = regular + (strong ? "-SmBld" : "")
        return NSFont(name: name, size: size) ?? .systemFont(ofSize: size, weight: strong ? .semibold : .regular)
    }
}

enum SettingsTheme: String, CaseIterable, Identifiable {
    case system, lavender, porcelain, latte, snow, graphite, mocha, polar

    var id: Self { self }

    var title: String {
        switch self {
        case .system: "System Appearance"
        case .lavender: "Lavender"
        case .porcelain: "Porcelain White"
        case .latte: "Latte"
        case .snow: "Snow Storm"
        case .graphite: "Graphite"
        case .mocha: "Mocha"
        case .polar: "Polar Night"
        }
    }

    var preferredScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .graphite, .mocha, .polar: .dark
        default: .light
        }
    }

    var windowAppearance: NSAppearance? {
        preferredScheme.flatMap { NSAppearance(named: $0 == .dark ? .darkAqua : .aqua) }
    }

    func palette(for scheme: ColorScheme) -> SettingsPalette {
        switch self {
        case .system: (scheme == .dark ? Self.graphite : .lavender).palette(for: scheme)
        case .lavender: SettingsPalette(0xFAF9FC, 0xEFEDF7, 0x65598D, 0xE4DDF5, 0xDED9ED, 0xF9ECDC)
        case .porcelain: SettingsPalette(0xFFFFFF, 0xF3F6F8, 0x295C72, 0xDCECF1, 0xDCE4E8, 0xFFF2D9)
        case .latte: SettingsPalette(0xFCFAF7, 0xEFF1F5, 0x64409C, 0xE9DFF6, 0xDFD9E6, 0xF8E8D5)
        case .snow: SettingsPalette(0xF5F7FB, 0xECEFF4, 0x405F88, 0xD8E3F1, 0xD8DEE9, 0xF4E8CF)
        case .graphite: SettingsPalette(0x242329, 0x2D2B35, 0xAA9ED4, 0x463F5A, 0x494553, 0x473725, control: 0x6D568B)
        case .mocha: SettingsPalette(0x1E1E2E, 0x181825, 0xCBA6F7, 0x423450, 0x45475A, 0x443344, control: 0x6C4C91)
        case .polar: SettingsPalette(0x2E3440, 0x272C36, 0x88C0D0, 0x3E5465, 0x4C566A, 0x514B3E, control: 0x365E70)
        }
    }
}

struct SettingsPalette {
    let surface: Color
    let sidebar: Color
    let action: Color
    let control: Color
    let selection: Color
    let line: Color
    let permission: Color
    let selectionColor: NSColor
    let actionColor: NSColor

    init(_ surface: UInt32, _ sidebar: UInt32, _ action: UInt32, _ selection: UInt32,
         _ line: UInt32, _ permission: UInt32, control: UInt32? = nil) {
        self.surface = Color(nsColor: Self.rgb(surface))
        self.sidebar = Color(nsColor: Self.rgb(sidebar))
        actionColor = Self.rgb(action)
        self.action = Color(nsColor: actionColor)
        self.control = Color(nsColor: Self.rgb(control ?? action))
        selectionColor = Self.rgb(selection)
        self.selection = Color(nsColor: selectionColor)
        self.line = Color(nsColor: Self.rgb(line))
        self.permission = Color(nsColor: Self.rgb(permission))
    }

    private static func rgb(_ hex: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255,
                green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}
