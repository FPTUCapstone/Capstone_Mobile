import XCTest

@testable import TripMateOfflineCore

final class OfflineMapRulesTests: XCTestCase {
  func testRegionIdAcceptsOnlySafeCharactersUpTo128() {
    XCTAssertTrue(OfflineMapRules.isValidRegionId("a-Z_9"))
    XCTAssertTrue(OfflineMapRules.isValidRegionId(String(repeating: "a", count: 128)))
    for id in ["", String(repeating: "a", count: 129), "a/b", "..", "a b", "đ", "a\n"] {
      XCTAssertFalse(OfflineMapRules.isValidRegionId(id), id)
    }
  }

  func testLimitMustBeBetweenOneByteAndTheMaximum() {
    XCTAssertEqual(OfflineMapRules.maxBytes, 150_000_000)
    XCTAssertTrue(OfflineMapRules.isValidLimit(1))
    XCTAssertTrue(OfflineMapRules.isValidLimit(150_000_000))
    for bytes: Int64 in [0, -1, 150_000_001] {
      XCTAssertFalse(OfflineMapRules.isValidLimit(bytes), "\(bytes)")
    }
  }

  func testCoverageMustBeAPolygonOrMultiPolygon() {
    XCTAssertTrue(OfflineMapRules.isSupportedGeometryType("Polygon"))
    XCTAssertTrue(OfflineMapRules.isSupportedGeometryType("MultiPolygon"))
    XCTAssertFalse(OfflineMapRules.isSupportedGeometryType("Point"))
    XCTAssertFalse(OfflineMapRules.isSupportedGeometryType(nil))
  }

  func testFreeBytesPrefersImportantUsageCapacityAndFallsBack() {
    XCTAssertEqual(OfflineMapRules.freeBytes(important: 500, fallback: 100), 500)
    XCTAssertEqual(OfflineMapRules.freeBytes(important: nil, fallback: 100), 100)
    XCTAssertEqual(OfflineMapRules.freeBytes(important: 0, fallback: 100), 100)
    XCTAssertNil(OfflineMapRules.freeBytes(important: nil, fallback: nil))
  }
}
