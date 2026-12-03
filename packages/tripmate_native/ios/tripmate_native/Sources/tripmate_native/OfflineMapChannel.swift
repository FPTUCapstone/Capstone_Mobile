import Flutter
import Foundation
import MapboxMaps

/// iOS counterpart of OfflineMapChannel.kt: same methods, arguments, result keys,
/// error codes and cleanup rules. Mapbox callbacks are moved to the main thread,
/// which is where all state here is read and written.
final class OfflineMapChannel {
  static let name = "com.tripmate.trip_mate_mobile/offline_map"
  private static let styleURIString = "mapbox://styles/mapbox/standard"
  private static let styleURI = StyleURI.standard

  private final class Download {
    let lease: OfflineMapOperationGate.Lease
    let limit: Int64
    let result: FlutterResult
    var styleHandle: Cancelable?
    var tileHandle: Cancelable?
    var styleBytes: Int64 = 0
    var finished = false
    var id: String { lease.id }

    init(lease: OfflineMapOperationGate.Lease, limit: Int64, result: @escaping FlutterResult) {
      self.lease = lease
      self.limit = limit
      self.result = result
    }
  }

  private struct InvalidRequest: Error {}

  private let channel: FlutterMethodChannel
  private let gate = OfflineMapOperationGate.shared
  private lazy var offlineManager = OfflineManager()
  private var root: URL?
  private var store: TileStore?
  private var active: Download?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: Self.name, binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterMethodNotImplemented)
        return
      }
      self.handle(call, result)
    }
  }

  func dispose() {
    channel.setMethodCallHandler(nil)
    guard let job = active, !job.finished else { return }
    abort(job) { _ in
      job.result(
        Self.error("cancelled", "Offline operation cancelled when the engine detached"))
    }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    do {
      let arguments = call.arguments as? [String: Any] ?? [:]
      switch call.method {
      case "initialize":
        _ = try initialize()
        result(nil)
      case "storage":
        try storage(result)
      case "download":
        try download(arguments, result)
      case "estimate":
        try estimate(arguments, result)
      case "cancel":
        cancel(result)
      case "verify":
        try verify(regionId(arguments), result)
      case "regions":
        try regions(result)
      case "remove":
        try remove(regionId(arguments), result)
      default:
        result(FlutterMethodNotImplemented)
      }
    } catch {
      result(Self.error("offline_map_failed", "Offline map operation failed"))
    }
  }

  // MARK: - Storage

  /// Configure before creating any offline map view; the SDK uses global options.
  private func initialize() throws -> TileStore {
    if let store { return store }
    let directory = try StorageLocations.excludedDirectory(
      named: "offline-trips", in: StorageLocations.applicationSupport())
    let tiles = directory.appendingPathComponent("tiles", isDirectory: true)
    let styles = directory.appendingPathComponent("styles", isDirectory: true)
    try FileManager.default.createDirectory(at: tiles, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: styles, withIntermediateDirectories: true)
    let created = TileStore.shared(for: tiles)
    MapboxMapsOptions.tileStore = created
    MapboxMapsOptions.dataPath = styles
    root = directory
    store = created
    return created
  }

  private func storage(_ result: FlutterResult) throws {
    _ = try initialize()
    guard let root else { throw InvalidRequest() }
    // Read from the existing root: "packages" is only created by the Dart side.
    let values = try root.resourceValues(forKeys: [
      .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey,
    ])
    guard
      let freeBytes = OfflineMapRules.freeBytes(
        important: values.volumeAvailableCapacityForImportantUsage,
        fallback: values.volumeAvailableCapacity)
    else { throw InvalidRequest() }
    result([
      "path": root.appendingPathComponent("packages", isDirectory: true).path,
      "freeBytes": freeBytes,
    ])
  }

  private func regions(_ result: @escaping FlutterResult) throws {
    let store = try initialize()
    store.allTileRegions { expected in
      DispatchQueue.main.async {
        switch expected {
        case .success(let regions):
          result(regions.map { $0.id })
        case .failure:
          result(Self.error("regions_unavailable", "Offline map regions could not be read"))
        }
      }
    }
  }

  private func remove(_ id: String, _ result: @escaping FlutterResult) throws {
    _ = try initialize()
    try requireValid(id)
    guard let lease = gate.beginRemoval(id) else {
      result(Self.error("busy", "An offline map operation is active"))
      return
    }
    cleanup(lease) { success in
      self.gate.finish(lease)
      if success {
        result(nil)
      } else {
        result(Self.error("cleanup_failed", "Offline map cleanup is incomplete"))
      }
    }
  }

  // MARK: - Estimate and download

  private func download(_ arguments: [String: Any], _ result: @escaping FlutterResult) throws {
    let store = try initialize()
    let id = try regionId(arguments)
    guard let limit = (arguments["maxBytes"] as? NSNumber)?.int64Value,
      OfflineMapRules.isValidLimit(limit)
    else { throw InvalidRequest() }
    try requireValid(id)
    let geometry = try geometry(arguments)
    guard let lease = gate.beginDownload(id) else {
      result(Self.error("busy", "An offline map operation is active"))
      return
    }
    let job = Download(lease: lease, limit: limit, result: result)
    active = job
    store.tileRegion(forId: id) { existing in
      DispatchQueue.main.async {
        if job.finished { return }
        guard case .failure(let error) = existing, Self.isMissingRegion(error) else {
          job.finished = true
          self.finish(job)
          job.result(Self.error("region_exists_or_unavailable", "Use a new offline generation"))
          return
        }
        if self.gate.claimNewRegion(job.lease) { self.loadStyle(job, geometry) }
      }
    }
  }

  private func estimate(_ arguments: [String: Any], _ result: @escaping FlutterResult) throws {
    let store = try initialize()
    let id = try regionId(arguments)
    try requireValid(id)
    let geometry = try geometry(arguments)
    guard let options = loadOptions(geometry) else { throw InvalidRequest() }
    guard let lease = gate.beginEstimate(id) else {
      result(Self.error("busy", "An offline map operation is active"))
      return
    }
    let job = Download(lease: lease, limit: OfflineMapRules.maxBytes, result: result)
    active = job
    // Timeouts are in seconds here; the Android SDK takes milliseconds.
    let estimateOptions = TileRegionEstimateOptions(
      errorMargin: 0.1, preciseEstimationTimeout: 5, timeout: 10, extraOptions: nil)
    job.tileHandle = store.estimateTileRegion(
      forId: id,
      loadOptions: options,
      estimateOptions: estimateOptions,
      progress: { _ in },
      completion: { expected in
        DispatchQueue.main.async {
          if job.finished { return }
          guard case .success(let estimate) = expected else {
            job.finished = true
            self.finish(job)
            result(nil)
            return
          }
          self.offlineManager.stylePack(for: Self.styleURI) { expectedStyle in
            DispatchQueue.main.async {
              if job.finished { return }
              let style = Self.completeStyle(expectedStyle)
              job.finished = true
              self.finish(job)
              // Style size is unknown on first download; never report a
              // tile-only estimate as the complete map-package size.
              if let style {
                result(Int64(estimate.storageSize) + Int64(style.completedResourceSize))
              } else {
                result(nil)
              }
            }
          }
        }
      })
  }

  private func loadStyle(_ job: Download, _ geometry: Geometry) {
    offlineManager.stylePack(for: Self.styleURI) { expected in
      DispatchQueue.main.async {
        if job.finished { return }
        if let existing = Self.completeStyle(expected) {
          job.styleBytes = Int64(existing.completedResourceSize)
          self.loadTiles(job, geometry)
          return
        }
        guard
          let options = StylePackLoadOptions(
            glyphsRasterizationMode: .ideographsRasterizedLocally,
            metadata: nil,
            acceptExpired: true)
        else {
          self.fail(job, "style_incomplete")
          return
        }
        job.styleHandle = self.offlineManager.loadStylePack(
          for: Self.styleURI,
          loadOptions: options,
          progress: { progress in
            DispatchQueue.main.async {
              if !job.finished {
                self.report(
                  job, Int64(progress.completedResourceSize),
                  Int64(progress.completedResourceCount), Int64(progress.requiredResourceCount))
              }
            }
          },
          completion: { loaded in
            DispatchQueue.main.async {
              if job.finished { return }
              guard let pack = Self.completeStyle(loaded) else {
                self.fail(job, "style_incomplete")
                return
              }
              job.styleBytes = Int64(pack.completedResourceSize)
              self.loadTiles(job, geometry)
            }
          })
      }
    }
  }

  private func loadTiles(_ job: Download, _ geometry: Geometry) {
    if job.styleBytes >= job.limit {
      fail(job, "size_limit")
      return
    }
    guard let store, let options = loadOptions(geometry) else {
      fail(job, "tiles_incomplete")
      return
    }
    job.tileHandle = store.loadTileRegion(
      forId: job.id,
      loadOptions: options,
      progress: { progress in
        DispatchQueue.main.async {
          if !job.finished {
            self.report(
              job, job.styleBytes + Int64(progress.completedResourceSize),
              Int64(progress.completedResourceCount), Int64(progress.requiredResourceCount))
          }
        }
      },
      completion: { loaded in
        DispatchQueue.main.async {
          if job.finished { return }
          guard case .success(let region) = loaded,
            region.requiredResourceCount == region.completedResourceCount
          else {
            self.fail(job, "tiles_incomplete")
            return
          }
          if job.styleBytes + Int64(region.completedResourceSize) > job.limit {
            self.fail(job, "size_limit")
            return
          }
          job.finished = true
          self.finish(job)
          job.result(Self.resourceMap(region, styleBytes: job.styleBytes))
        }
      })
  }

  private func report(_ job: Download, _ bytes: Int64, _ completed: Int64, _ required: Int64) {
    if bytes > job.limit {
      fail(job, "size_limit")
      return
    }
    channel.invokeMethod(
      "progress",
      arguments: [
        "regionId": job.id, "bytes": bytes, "completed": completed, "required": required,
      ])
  }

  // MARK: - Failure, cancellation and cleanup

  private func fail(_ job: Download, _ code: String) {
    if job.finished { return }
    abort(job) { success in
      job.result(
        Self.error(success ? code : "cleanup_failed", "Offline map download did not complete"))
    }
  }

  private func cancel(_ result: @escaping FlutterResult) {
    guard let job = active else {
      if gate.isBusy {
        result(Self.error("cleanup_pending", "An offline map operation is still pending"))
      } else {
        result(nil)
      }
      return
    }
    if job.finished {
      result(Self.error("cleanup_pending", "Offline map cleanup is pending"))
      return
    }
    abort(job) { success in
      job.result(
        Self.error(success ? "cancelled" : "cleanup_failed", "Offline download cancelled"))
      if success {
        result(nil)
      } else {
        result(Self.error("cleanup_failed", "Offline map cleanup is incomplete"))
      }
    }
  }

  /// Stops an unfinished job, removes what it owns, releases its lease and then
  /// reports whether the cleanup succeeded.
  private func abort(_ job: Download, _ completed: @escaping (Bool) -> Void) {
    job.finished = true
    _ = gate.beginCleanup(job.lease)
    job.styleHandle?.cancel()
    job.tileHandle?.cancel()
    cleanup(job.lease) { success in
      self.finish(job)
      completed(success)
    }
  }

  private func finish(_ job: Download) {
    gate.finish(job.lease)
    if active === job { active = nil }
  }

  /// Retain the shared style while any other region refers to it. Native eviction
  /// can be deferred; success means references removed, not disk bytes freed.
  private func cleanup(
    _ lease: OfflineMapOperationGate.Lease, _ completed: @escaping (Bool) -> Void
  ) {
    guard gate.shouldRemoveRegion(lease), let store else {
      completed(true)
      return
    }
    store.removeRegion(forId: lease.id) { removed in
      DispatchQueue.main.async {
        if case .failure(let error) = removed, !Self.isMissingRegion(error) {
          completed(false)
          return
        }
        store.allTileRegions { remaining in
          DispatchQueue.main.async {
            guard case .success(let regions) = remaining else {
              completed(false)
              return
            }
            if !regions.isEmpty {
              completed(true)
              return
            }
            self.offlineManager.removeStylePack(for: Self.styleURI) { style in
              DispatchQueue.main.async {
                if case .failure(let error) = style, !Self.isMissingStyle(error) {
                  completed(false)
                } else {
                  completed(true)
                }
              }
            }
          }
        }
      }
    }
  }

  // MARK: - Verification

  private func verify(_ id: String, _ result: @escaping FlutterResult) throws {
    let store = try initialize()
    try requireValid(id)
    store.tileRegion(forId: id) { expected in
      DispatchQueue.main.async {
        guard case .success(let region) = expected,
          region.completedResourceCount == region.requiredResourceCount,
          region.completedResourceSize > 0
        else {
          result(Self.error("incomplete", "Offline tiles are missing"))
          return
        }
        self.offlineManager.stylePack(for: Self.styleURI) { expectedStyle in
          DispatchQueue.main.async {
            guard let style = Self.completeStyle(expectedStyle) else {
              result(Self.error("incomplete", "Offline style is missing"))
              return
            }
            store.tileRegionContainsDescriptors(forId: id, descriptors: [self.descriptor()]) {
              contains in
              DispatchQueue.main.async {
                if case .success(true) = contains {
                  result(
                    Self.resourceMap(region, styleBytes: Int64(style.completedResourceSize)))
                } else {
                  result(Self.error("incomplete", "Offline coverage is missing"))
                }
              }
            }
          }
        }
      }
    }
  }

  // MARK: - Helpers

  private func regionId(_ arguments: [String: Any]) throws -> String {
    guard let id = arguments["regionId"] as? String else { throw InvalidRequest() }
    return id
  }

  private func requireValid(_ id: String) throws {
    guard OfflineMapRules.isValidRegionId(id) else { throw InvalidRequest() }
  }

  private func geometry(_ arguments: [String: Any]) throws -> Geometry {
    guard let value = arguments["geometry"] as? [String: Any],
      OfflineMapRules.isSupportedGeometryType(value["type"] as? String)
    else { throw InvalidRequest() }
    let data = try JSONSerialization.data(withJSONObject: value)
    return try JSONDecoder().decode(Geometry.self, from: data)
  }

  private func descriptor() -> TilesetDescriptor {
    offlineManager.createTilesetDescriptor(
      for: TilesetDescriptorOptions(
        styleURI: Self.styleURI,
        zoomRange: 10...16,
        pixelRatio: nil,
        tilesets: nil,
        stylePackOptions: nil,
        extraOptions: nil))
  }

  private func loadOptions(_ geometry: Geometry) -> TileRegionLoadOptions? {
    TileRegionLoadOptions(
      geometry: geometry,
      descriptors: [descriptor()],
      metadata: nil,
      acceptExpired: true,
      networkRestriction: NetworkRestriction.none,
      averageBytesPerSecond: nil,
      extraOptions: nil)
  }

  private static func completeStyle<Failure: Error>(
    _ result: Result<StylePack, Failure>
  ) -> StylePack? {
    guard case .success(let pack) = result,
      pack.requiredResourceCount == pack.completedResourceCount,
      pack.completedResourceSize > 0
    else { return nil }
    return pack
  }

  private static func isMissingRegion(_ error: Error) -> Bool {
    if case .some(.doesNotExist) = error as? TileRegionError { return true }
    return false
  }

  private static func isMissingStyle(_ error: Error) -> Bool {
    if case .some(.doesNotExist) = error as? StylePackError { return true }
    return false
  }

  private static func resourceMap(_ region: TileRegion, styleBytes: Int64) -> [String: Any] {
    [
      "regionId": region.id,
      "styleUri": styleURIString,
      "styleBytes": styleBytes,
      "tileBytes": Int64(region.completedResourceSize),
    ]
  }

  private static func error(_ code: String, _ message: String) -> FlutterError {
    FlutterError(code: code, message: message, details: nil)
  }
}
