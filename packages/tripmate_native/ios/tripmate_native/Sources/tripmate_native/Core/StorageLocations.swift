import Foundation

enum StorageLocations {
  static func applicationSupport() throws -> URL { FileManager.default.temporaryDirectory }

  static func excludedDirectory(named name: String, in base: URL) throws -> URL {
    base.appendingPathComponent(name, isDirectory: true)
  }
}
