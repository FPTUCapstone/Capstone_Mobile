import Foundation

/// Input rules shared with OfflineMapChannel.kt.
enum OfflineMapRules {
  static let maxBytes: Int64 = 150_000_000

  private static let regionIdCharacters = Set(
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-".unicodeScalars)

  /// `[A-Za-z0-9_-]{1,128}`, matched against the whole string.
  static func isValidRegionId(_ id: String) -> Bool {
    let scalars = id.unicodeScalars
    return (1...128).contains(scalars.count) && scalars.allSatisfy(regionIdCharacters.contains)
  }

  static func isValidLimit(_ bytes: Int64) -> Bool { bytes >= 1 && bytes <= maxBytes }

  static func isSupportedGeometryType(_ type: String?) -> Bool {
    type == "Polygon" || type == "MultiPolygon"
  }

  /// The "important usage" figure counts purgeable space; it is 0 or absent
  /// where iOS cannot compute it.
  static func freeBytes(important: Int64?, fallback: Int?) -> Int64? {
    if let important, important > 0 { return important }
    return fallback.map(Int64.init)
  }
}
