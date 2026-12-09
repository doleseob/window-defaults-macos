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

enum SettingsTheme {
    static let surface = tint(0xFAF9FC, dark: 0x25232D)
    static let sidebar = tint(0xEFEDF7, dark: 0x302C40)
    static let action = tint(0x65598D, dark: 0xB8A9F1)
    static let selectionColor = adaptive(0xE4DDF5, dark: 0x453B63)
    static let selection = Color(nsColor: selectionColor)
    static let line = tint(0xDED9ED, dark: 0x493F5C)
    static let permission = tint(0xF9ECDC, dark: 0x403528)

    private static func tint(_ light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: adaptive(light, dark: dark))
    }

    private static func adaptive(_ light: UInt32, dark: UInt32) -> NSColor {
        NSColor(name: nil) { appearance in
            let value = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat((value >> 16) & 255) / 255,
                           green: CGFloat((value >> 8) & 255) / 255,
                           blue: CGFloat(value & 255) / 255, alpha: 1)
        }
    }
}
