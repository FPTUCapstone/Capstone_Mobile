import XCTest

@testable import TripMateOfflineCore

final class StorageLocationsTests: XCTestCase {
  private var base: URL!

  override func setUpWithError() throws {
    base = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
  }

  override func tearDownWithError() throws {
    try? FileManager.default.removeItem(at: base)
  }

  func testExcludedDirectoryIsCreatedAndLeftOutOfBackup() throws {
    let directory = try StorageLocations.excludedDirectory(named: "offline-sync", in: base)

    var isDirectory: ObjCBool = false
    XCTAssertTrue(FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDirectory))
    XCTAssertTrue(isDirectory.boolValue)
    XCTAssertEqual(directory.lastPathComponent, "offline-sync")
    // A fresh URL, so the value is read from disk rather than from a cache.
    let values = try URL(fileURLWithPath: directory.path)
      .resourceValues(forKeys: [.isExcludedFromBackupKey])
    XCTAssertEqual(values.isExcludedFromBackup, true)
  }

  func testExcludedDirectoryKeepsExistingContent() throws {
    let first = try StorageLocations.excludedDirectory(named: "offline-trips", in: base)
    let file = first.appendingPathComponent("keep.txt")
    try Data("keep".utf8).write(to: file)

    let second = try StorageLocations.excludedDirectory(named: "offline-trips", in: base)

    XCTAssertEqual(second.path, first.path)
    XCTAssertEqual(try Data(contentsOf: file), Data("keep".utf8))
  }

  func testApplicationSupportIsInsideTheLibraryFolder() throws {
    let support = try StorageLocations.applicationSupport()

    XCTAssertTrue(support.path.hasSuffix("Library/Application Support"), support.path)
  }
}
