// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "GalleryNotebook",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../..")],
    targets: [
        .executableTarget(name: "GalleryNotebook",
                          dependencies: [.product(name: "NSHUI", package: "NSHUI")],
                          resources: [.copy("GalleryModule"), .copy("Labels.json")])
    ]
)
