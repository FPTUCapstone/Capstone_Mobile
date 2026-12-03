// swift-tools-version: 5.9
// Test-only package: CI copies ../ios/tripmate_native/Sources/tripmate_native/Core
// into Sources/TripMateOfflineCore, so these tests need neither Flutter nor Mapbox.
import PackageDescription

let package = Package(
  name: "TripMateOfflineCore",
  platforms: [.iOS("15.0")],
  products: [
    .library(name: "TripMateOfflineCore", targets: ["TripMateOfflineCore"])
  ],
  targets: [
    .target(name: "TripMateOfflineCore"),
    .testTarget(name: "TripMateOfflineCoreTests", dependencies: ["TripMateOfflineCore"]),
  ]
)
