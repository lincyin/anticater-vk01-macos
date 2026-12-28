import Foundation

/// Pick the first supported language, including an app-specific macOS preference.
/// A Chinese regional or script variant uses the Simplified Chinese translation.
package enum InterfaceLanguage: String, CaseIterable, Sendable {
    case english = "en"
    case chinese = "zh-Hans"

    package static func preferred(in languages: [String]) -> Self {
        for identifier in languages {
            let code = identifier.prefix { $0 != "-" && $0 != "_" }.lowercased()
            if code == "en" { return .english }
            if code == "zh" { return .chinese }
        }
        return .english
    }

    package static var current: Self { preferred(in: Locale.preferredLanguages) }

    #if SWIFT_PACKAGE
        private static let resources = Bundle.module
    #else
        private static let resources = Bundle.main
    #endif

    private static let catalogs: [Self: Bundle] = {
        var result: [Self: Bundle] = [:]
        for language in allCases {
            // SwiftPM lowercases localization directory names when copying them.
            for name in [language.rawValue, language.rawValue.lowercased()] {
                if let url = resources.resourceURL?.appendingPathComponent(name + ".lproj"),
                    let bundle = Bundle(url: url)
                {
                    result[language] = bundle
                    break
                }
            }
        }
        return result
    }()

    var catalog: Bundle? { Self.catalogs[self] }

    func string(_ english: String) -> String {
        catalog?.localizedString(forKey: english, value: english, table: nil) ?? english
    }
}

/// Use English as the fallback for a missing translation. Only format explicit
/// arguments, so a percent sign in a user-defined profile name stays literal.
package func tr(_ english: String, _ arguments: CVarArg...) -> String {
    let format = InterfaceLanguage.current.string(english)
    return arguments.isEmpty ? format : String(format: format, arguments: arguments)
}

package func writeTitle(_ count: Int) -> String {
    count == 1 ? tr("Write 1 Change…") : tr("Write %ld Changes…", count)
}
