// swift-tools-version: 6.0
// Paya's copy of the MIT "talktofit-3d-exercises" player (see LICENSE).
// Renamed module and types so they don't clash with Paya's own `Exercise`.
import PackageDescription

let package = Package(
  name: "Paya3D",
  platforms: [.iOS(.v18)],
  products: [
    .library(name: "Paya3D", targets: ["Paya3D"])
  ],
  targets: [
    .target(
      name: "Paya3D",
      path: "Sources/Paya3D",
      resources: [.copy("Data")],
      swiftSettings: [.swiftLanguageMode(.v5)]
    )
  ]
)
