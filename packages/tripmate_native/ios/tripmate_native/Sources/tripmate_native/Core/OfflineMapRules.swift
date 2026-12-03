import Foundation

enum OfflineMapRules {
  static let maxBytes: Int64 = 0
  static func isValidRegionId(_ id: String) -> Bool { false }
  static func isValidLimit(_ bytes: Int64) -> Bool { false }
  static func isSupportedGeometryType(_ type: String?) -> Bool { false }
  static func freeBytes(important: Int64?, fallback: Int?) -> Int64? { nil }
}
