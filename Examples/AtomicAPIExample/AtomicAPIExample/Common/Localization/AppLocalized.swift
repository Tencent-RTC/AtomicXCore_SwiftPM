import Foundation

/// Resolve an app-language string. Keep dynamic values in one format template so each
/// translation can choose its own word order (for example, %1$@ and %2$ld).
func localize(_ key: String, _ arguments: CVarArg...) -> String {
    let text = Bundle.main.localizedString(forKey: key, value: nil, table: "Localized")
    guard !arguments.isEmpty else { return text }
    return String(format: text, locale: Locale.current, arguments: arguments)
}
