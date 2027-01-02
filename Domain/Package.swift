// swift-tools-version: 6.4
import PackageDescription

let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]

let package = Package(
  name: "Domain",
  platforms: [.iOS(.v27)],
  products: [
    .library(name: "Tracking", targets: ["Tracking"]),
    .library(name: "FamilySharing", targets: ["FamilySharing"]),
  ],
  targets: [
    .target(name: "FamilySharing", swiftSettings: strict),
    .target(
      name: "Tracking", dependencies: ["FamilySharing"],
      resources: [
        .copy("Resources/foods.json"), .copy("Resources/everyday-foods.txt"),
        .copy("Resources/food-kinds.txt"), .copy("Resources/dishes.txt"),
      ],
      swiftSettings: strict),
    .target(name: "TestSupport", dependencies: ["Tracking"], swiftSettings: strict),
    .testTarget(
      name: "TrackingTests", dependencies: ["Tracking", "TestSupport"], swiftSettings: strict),
    .testTarget(
      name: "FamilySharingTests", dependencies: ["FamilySharing", "TestSupport"],
      swiftSettings: strict),
  ],
  swiftLanguageModes: [.v6]
)
