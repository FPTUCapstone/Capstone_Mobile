import Foundation

/// Process-wide leases keep asynchronous SDK mutations from overlapping,
/// including callbacks belonging to an engine that has already detached.
/// Mirrors OfflineMapOperationGate.kt.
final class OfflineMapOperationGate {
  enum Kind { case download, estimate, removal }

  final class Lease {
    let id: String
    let kind: Kind
    fileprivate var ownsRegion: Bool
    fileprivate var cleaning: Bool

    fileprivate init(id: String, kind: Kind) {
      self.id = id
      self.kind = kind
      ownsRegion = kind == .removal
      cleaning = kind == .removal
    }
  }

  static let shared = OfflineMapOperationGate()

  private let lock = NSLock()
  private var current: Lease?

  func beginDownload(_ id: String) -> Lease? { begin(id, .download) }
  func beginEstimate(_ id: String) -> Lease? { begin(id, .estimate) }
  func beginRemoval(_ id: String) -> Lease? { begin(id, .removal) }

  /// Called only after the SDK confirms the region does not already exist.
  func claimNewRegion(_ lease: Lease) -> Bool {
    locked {
      guard current === lease, !lease.cleaning, lease.kind == .download else { return false }
      lease.ownsRegion = true
      return true
    }
  }

  func beginCleanup(_ lease: Lease) -> Bool {
    locked {
      guard current === lease, !lease.cleaning else { return false }
      lease.cleaning = true
      return true
    }
  }

  func shouldRemoveRegion(_ lease: Lease) -> Bool {
    locked { current === lease && lease.ownsRegion }
  }

  func finish(_ lease: Lease) {
    locked {
      if current === lease { current = nil }
    }
  }

  var isBusy: Bool { locked { current != nil } }

  private func begin(_ id: String, _ kind: Kind) -> Lease? {
    locked {
      guard current == nil else { return nil }
      let lease = Lease(id: id, kind: kind)
      current = lease
      return lease
    }
  }

  private func locked<T>(_ body: () -> T) -> T {
    lock.lock()
    defer { lock.unlock() }
    return body()
  }
}
