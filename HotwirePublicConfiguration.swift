import Foundation

/// Configure MIATAOrigin in Info.plist before building HOTWIRE.
/// Require HTTPS by default; never fall back to a developer's private endpoint.
enum HotwirePublicConfiguration {
    static let origin: String = {
        let fallback = "https://miata.example.invalid"
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "MIATAOrigin") as? String,
              let components = URLComponents(string: raw),
              components.scheme?.lowercased() == "https", components.host != nil,
              components.user == nil, components.password == nil,
              components.query == nil, components.fragment == nil,
              components.path.isEmpty || components.path == "/" else { return fallback }
        return raw.hasSuffix("/") ? String(raw.dropLast()) : raw
    }()
}