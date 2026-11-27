// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "GalleryNotebook",
    platforms: [.macOS(.v14)],
    // Name the local package explicitly; otherwise SwiftPM derives it from the checkout's folder name.
    dependencies: [.package(name: "NSHUI", path: "../..")],
    targets: [
        .executableTarget(name: "GalleryNotebook",
                          dependencies: [.product(name: "NSHUI", package: "NSHUI")],
                          resources: [.copy("GalleryModule"), .copy("Labels.json")])
    ]
)
