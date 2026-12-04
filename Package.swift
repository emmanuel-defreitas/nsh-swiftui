// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "NSHUI",
    platforms: [.macOS(.v14)],
    products: [.library(name: "NSHUI", targets: ["NSHUI"])],
    targets: [
        .target(name: "NSHUI"),
        .testTarget(name: "NSHUITests", dependencies: ["NSHUI"], resources: [.copy("DashboardModule")])
    ]
)
