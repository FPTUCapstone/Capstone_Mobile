// swift-tools-version: 5.9
import PackageDescription

// Keep in step with mapbox_maps_flutter_mobile's Package.swift (3.33.0 pins 11.33.0).
let mapboxMapsVersion: Version = "11.33.0"

let package = Package(
  name: "tripmate_native",
  platforms: [.iOS("15.0")],
  products: [
    .library(name: "tripmate-native", targets: ["tripmate_native"])
  ],
  dependencies: [
    .package(url: "https://github.com/mapbox/mapbox-maps-ios.git", exact: mapboxMapsVersion)
  ],
  targets: [
    .target(
      name: "tripmate_native",
      dependencies: [
        .product(name: "MapboxMaps", package: "mapbox-maps-ios")
      ]
    )
  ]
)
