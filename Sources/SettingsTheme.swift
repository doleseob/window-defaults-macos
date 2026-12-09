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
    case system, lavender, porcelain, latte, snow, gruvboxLight, solarizedLight, rosePineDawn
    case graphite, mocha, polar, rosePineMoon

    var id: Self { self }

    var title: String {
        switch self {
        case .system: "macOS Default"
        case .lavender: "Lavender"
        case .porcelain: "Porcelain White"
        case .latte: "Latte"
        case .snow: "Snow Storm"
        case .gruvboxLight: "Gruvbox Light"
        case .solarizedLight: "Solarized Light"
        case .rosePineDawn: "Rosé Pine Dawn"
        case .graphite: "Graphite"
        case .mocha: "Mocha"
        case .polar: "Polar Night"
        case .rosePineMoon: "Rosé Pine Moon"
        }
    }

    var preferredScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .graphite, .mocha, .polar, .rosePineMoon: .dark
        default: .light
        }
    }

    var windowAppearance: NSAppearance? {
        preferredScheme.flatMap { NSAppearance(named: $0 == .dark ? .darkAqua : .aqua) }
    }

    var palette: SettingsPalette {
        switch self {
        case .system: .macOS
        case .lavender: SettingsPalette(0xFAF9FC, 0xEFEDF7, 0x65598D, 0xE4DDF5, 0xDED9ED, 0xF9ECDC)
        case .porcelain: SettingsPalette(0xFFFFFF, 0xF3F6F8, 0x295C72, 0xDCECF1, 0xDCE4E8, 0xFFF2D9)
        case .latte: SettingsPalette(0xFCFAF7, 0xEFF1F5, 0x64409C, 0xE9DFF6, 0xDFD9E6, 0xF8E8D5)
        case .snow: SettingsPalette(0xF5F7FB, 0xECEFF4, 0x405F88, 0xD8E3F1, 0xD8DEE9, 0xF4E8CF)
        case .gruvboxLight: SettingsPalette(0xF9F5D7, 0xF3E9BF, 0x7D5514, 0xEBDDAD, 0xE8DBAE, 0xF2E5BB)
        case .solarizedLight: SettingsPalette(0xFDF6E3, 0xEEE8D5, 0x984329, 0xEEDDC8, 0xE5D9C1, 0xF3E2BE)
        case .rosePineDawn: SettingsPalette(0xFAF4ED, 0xF3E9E4, 0x92525D, 0xEFDDE1, 0xE8D8D7, 0xF0E1D2)
        case .graphite: SettingsPalette(0x242329, 0x2D2B35, 0xAA9ED4, 0x463F5A, 0x494553, 0x473725, control: 0x6D568B)
        case .mocha: SettingsPalette(0x1E1E2E, 0x181825, 0xCBA6F7, 0x423450, 0x45475A, 0x443344, control: 0x6C4C91)
        case .polar: SettingsPalette(0x2E3440, 0x272C36, 0x88C0D0, 0x3E5465, 0x4C566A, 0x514B3E, control: 0x365E70)
        case .rosePineMoon: SettingsPalette(0x2A273F, 0x232136, 0xEA9A97, 0x514052, 0x44415A, 0x514052, control: 0x865361)
        }
    }
}

struct SettingsPalette {
    let surface: Color
    let sidebar: Color
    let action: Color
    let control: Color?
    let controlColor: NSColor?
    let selection: Color
    let line: Color
    let permission: Color
    let selectionColor: NSColor
    let actionColor: NSColor
    let usesSystemColors: Bool

    init(_ surface: UInt32, _ sidebar: UInt32, _ action: UInt32, _ selection: UInt32,
         _ line: UInt32, _ permission: UInt32, control: UInt32? = nil) {
        self.init(surface: Self.rgb(surface), sidebar: Self.rgb(sidebar), actionColor: Self.rgb(action),
                  selectionColor: Self.rgb(selection), line: Self.rgb(line), permission: Self.rgb(permission),
                  control: Self.rgb(control ?? action))
    }

    static var macOS: Self {
        Self(surface: .windowBackgroundColor, sidebar: .controlBackgroundColor, actionColor: .controlAccentColor,
             selectionColor: .unemphasizedSelectedContentBackgroundColor, line: .separatorColor,
             permission: .underPageBackgroundColor, control: nil)
    }

    private init(surface: NSColor, sidebar: NSColor, actionColor: NSColor, selectionColor: NSColor,
                 line: NSColor, permission: NSColor, control: NSColor?) {
        self.surface = Color(nsColor: surface)
        self.sidebar = Color(nsColor: sidebar)
        self.actionColor = actionColor
        self.action = Color(nsColor: actionColor)
        self.control = control.map { Color(nsColor: $0) }
        controlColor = control
        self.selectionColor = selectionColor
        self.selection = Color(nsColor: selectionColor)
        self.line = Color(nsColor: line)
        self.permission = Color(nsColor: permission)
        usesSystemColors = control == nil
    }

    private static func rgb(_ hex: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255,
                green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}
