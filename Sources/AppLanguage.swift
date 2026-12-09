import Foundation

enum AppLanguage: String, CaseIterable, Identifiable {
    case english = "en"
    case korean = "ko"
    case japanese = "ja"

    var id: Self { self }
    var locale: Locale { Locale(identifier: rawValue) }

    var name: String {
        switch self {
        case .english: "English"
        case .korean: "한국어"
        case .japanese: "日本語"
        }
    }

    func text(_ key: String) -> String {
        let bundle = Self.bundles[self]
        return bundle?.localizedString(forKey: key, value: key, table: nil) ?? key
    }

    func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: text(key), locale: locale, arguments: arguments)
    }

    private static let bundles = Dictionary(uniqueKeysWithValues: allCases.compactMap { language in
        Bundle.main.path(forResource: language.rawValue, ofType: "lproj")
            .flatMap(Bundle.init(path:))
            .map { (language, $0) }
    })
}

extension WindowLayout {
    func previewLabel(in language: AppLanguage) -> String {
        let format = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...2)).locale(language.locale)
        switch sizeMode {
        case .proportional:
            return language.format("Preview · %@ × %@%%", format.format(widthPercent), format.format(heightPercent))
        case .points:
            return language.format("Preview · %@ × %@ pt", format.format(pointWidth), format.format(pointHeight))
        }
    }
}

struct WindowMeasurement {
    let size: CGSize

    func description(in language: AppLanguage) -> String {
        func points(_ value: CGFloat) -> String {
            Double(value).formatted(.number.precision(.fractionLength(0...1)).locale(language.locale))
        }
        return language.format("Measured: %@ × %@ pt", points(size.width), points(size.height))
    }
}
