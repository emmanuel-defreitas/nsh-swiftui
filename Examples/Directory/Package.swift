// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "FieldGuide",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../..")],
    targets: [.executableTarget(name: "Directory", dependencies: [.product(name: "NSHUI", package: "NSHUI")],
                                resources: [.copy("FieldGuide"), .copy("Labels.json")])]
)
