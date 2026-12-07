import Foundation

/// A Dew sign-in link from the sign-in email: `<api>/auth/link#<token>` (the token stays in the fragment, which never
/// reaches a server). Caught when a page navigates to it, when another app opens it, or when it's pasted or dropped on
/// the sign-in window.
public struct DewMagicLink: Equatable, Sendable {
  public var token: String

  public init(token: String) {
    self.token = token
  }

  /// `apiBase`: the configured server (production, a dev deployment, or the mock mounted under a path).
  public static func parse(_ url: URL, apiBase: URL) -> DewMagicLink? {
    guard ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
          url.host(percentEncoded: false)?.lowercased() == apiBase.host(percentEncoded: false)?.lowercased(),
          url.port == apiBase.port else { return nil }
    let base = apiBase.path.hasSuffix("/") ? String(apiBase.path.dropLast()) : apiBase.path
    guard url.path == base + "/auth/link", let token = url.fragment(percentEncoded: false), token.count >= 20,
          token.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) else { return nil }
    return DewMagicLink(token: token)
  }

  /// A link pasted or dropped as text (trims spaces, quotes and angle brackets around it).
  public static func parse(text: String, apiBase: URL) -> DewMagicLink? {
    let trimmed = text.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "<>\"'")))
    guard let url = URL(string: trimmed) else { return nil }
    return parse(url, apiBase: apiBase)
  }
}

/// The session of the SigmaOS installed on this Mac (its sandbox preferences' `authToken`), for "Bring over your SigmaOS profile" (the SigmaOS token proves the SigmaOS account to
/// Dew's server). Read only when the user asks: macOS may ask for permission to access another app's data. Never logged.
public struct SigmaOSSession: Equatable, Sendable {
  public var token: String

  public init(token: String) {
    self.token = token
  }

  /// Release, then debug bundle.
  public static let bundleIDs = ["com.sigmaos.sigmaos.macos", "com.SigmaOS.SigmaOS"]

  /// Whether SigmaOS has left preferences on this Mac (no read of their contents, so no permission prompt).
  public static func isInstalled(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Bool {
    bundleIDs.contains { FileManager.default.fileExists(atPath: home.appendingPathComponent("Library/Containers/\($0)").path) }
  }

  public static func preferencesURL(bundleID: String, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
    home.appendingPathComponent("Library/Containers/\(bundleID)/Data/Library/Preferences/\(bundleID).plist")
  }

  /// The first SigmaOS preferences file with a token, or nil.
  public static func read(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> SigmaOSSession? {
    for id in bundleIDs {
      let url = preferencesURL(bundleID: id, home: home)
      guard let data = try? Data(contentsOf: url),
            let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
            let session = parse(plist) else { continue }
      return session
    }
    return nil
  }

  /// `authToken`: a plain string, or a JSON-encoded `Data` blob (SigmaOS's `@UserDefaultsBacked`).
  public static func parse(_ plist: [String: Any]) -> SigmaOSSession? {
    guard let token = string(plist["authToken"]), !token.isEmpty else { return nil }
    return SigmaOSSession(token: token)
  }

  static func string(_ value: Any?) -> String? {
    if let s = value as? String { return s }
    if let d = value as? Data {
      if let s = try? JSONDecoder().decode(String.self, from: d) { return s }
      return String(data: d, encoding: .utf8)
    }
    return nil
  }
}
