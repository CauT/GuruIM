// swift-tools-version: 5.8

import PackageDescription

let package = Package(
  name: "HamsterPerformanceGate",
  platforms: [
    .iOS(.v15),
  ],
  products: [
    .library(name: "HamsterPerformanceGate", targets: ["HamsterPerformanceGate"]),
  ],
  dependencies: [
    .package(path: "../Packages/HamsterKit"),
  ],
  targets: [
    .target(
      name: "HamsterPerformanceGate",
      dependencies: [
        "HamsterKit",
      ],
      path: "Sources/HamsterPerformanceGate"
    ),
    .testTarget(
      name: "HamsterPerformanceGateTests",
      dependencies: [
        "HamsterPerformanceGate",
        "HamsterKit",
      ],
      path: "Tests/HamsterPerformanceGateTests"
    ),
  ]
)
