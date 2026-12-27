// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "AirShift",
  defaultLocalization: "en",
  platforms: [.macOS(.v15)],
  products: [
    .executable(name: "AirShift", targets: ["AirShift"]),
    .executable(name: "AirShiftHelper", targets: ["AirShiftHelper"]),
  ],
  targets: [
    .target(name: "FanHardware", linkerSettings: [.linkedFramework("IOKit")]),
    .target(name: "AirShiftCore"),
    .executableTarget(
      name: "AirShift",
      dependencies: ["AirShiftCore", "FanHardware"],
      resources: [.process("Resources")]
    ),
    .executableTarget(name: "AirShiftHelper", dependencies: ["FanHardware"]),
    .testTarget(name: "AirShiftCoreTests", dependencies: ["AirShiftCore"]),
  ]
)
