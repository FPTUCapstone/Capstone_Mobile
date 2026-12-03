import XCTest

@testable import TripMateOfflineCore

/// Mirrors OfflineMapOperationGateTest.kt.
final class OfflineMapOperationGateTests: XCTestCase {
  func testCancelDuringPreflightCannotDeleteAnExistingRegion() throws {
    let gate = OfflineMapOperationGate()
    let job = try XCTUnwrap(gate.beginDownload("already-committed"))
    XCTAssertTrue(gate.beginCleanup(job))
    XCTAssertFalse(gate.shouldRemoveRegion(job))
    XCTAssertFalse(gate.claimNewRegion(job))
    gate.finish(job)
    XCTAssertFalse(gate.isBusy)
  }

  func testConfirmedNewGenerationOwnsOnlyItsStagingRegion() throws {
    let gate = OfflineMapOperationGate()
    let job = try XCTUnwrap(gate.beginDownload("new-generation"))
    XCTAssertTrue(gate.claimNewRegion(job))
    XCTAssertTrue(gate.beginCleanup(job))
    XCTAssertTrue(gate.shouldRemoveRegion(job))
    XCTAssertNil(gate.beginDownload("next-generation"))
    gate.finish(job)
    XCTAssertNotNil(gate.beginDownload("next-generation"))
  }

  func testAsynchronousLastRegionRemovalBlocksNewStyleDownload() throws {
    let gate = OfflineMapOperationGate()
    let removal = try XCTUnwrap(gate.beginRemoval("last-region"))
    XCTAssertTrue(gate.shouldRemoveRegion(removal))
    XCTAssertNil(gate.beginDownload("new-generation"))
    XCTAssertNil(gate.beginRemoval("another-region"))
    gate.finish(removal)
    XCTAssertNotNil(gate.beginDownload("new-generation"))
  }

  func testLateCallbackFromDisposedOwnerCannotReleaseNewOperation() throws {
    let gate = OfflineMapOperationGate()
    let disposed = try XCTUnwrap(gate.beginDownload("disposed-generation"))
    gate.finish(disposed)
    let current = try XCTUnwrap(gate.beginDownload("new-activity-generation"))
    gate.finish(disposed)
    XCTAssertTrue(gate.isBusy)
    XCTAssertFalse(gate.claimNewRegion(disposed))
    XCTAssertTrue(gate.claimNewRegion(current))
  }

  func testCleanupIsStartedOnlyOnce() throws {
    let gate = OfflineMapOperationGate()
    let job = try XCTUnwrap(gate.beginDownload("generation"))
    XCTAssertTrue(gate.beginCleanup(job))
    XCTAssertFalse(gate.beginCleanup(job))
  }
}
