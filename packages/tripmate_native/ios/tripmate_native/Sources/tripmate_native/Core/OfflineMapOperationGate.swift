import Foundation

final class OfflineMapOperationGate {
  enum Kind { case download, estimate, removal }

  final class Lease {
    let id: String
    let kind: Kind
    init(id: String, kind: Kind) {
      self.id = id
      self.kind = kind
    }
  }

  static let shared = OfflineMapOperationGate()

  func beginDownload(_ id: String) -> Lease? { nil }
  func beginEstimate(_ id: String) -> Lease? { nil }
  func beginRemoval(_ id: String) -> Lease? { nil }
  func claimNewRegion(_ lease: Lease) -> Bool { false }
  func beginCleanup(_ lease: Lease) -> Bool { false }
  func shouldRemoveRegion(_ lease: Lease) -> Bool { false }
  func finish(_ lease: Lease) {}
  var isBusy: Bool { false }
}
