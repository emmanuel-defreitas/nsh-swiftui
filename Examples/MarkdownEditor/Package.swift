// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "MarkdownEditor",
    platforms: [.macOS(.v14)],
    // Name the local package explicitly; otherwise SwiftPM derives it from the checkout's folder name.
    dependencies: [.package(name: "NSHUI", path: "../..")],
    targets: [
        .executableTarget(name: "MarkdownEditor",
                          dependencies: [.product(name: "NSHUI", package: "NSHUI")],
                          resources: [.copy("GalleryModule"), .copy("NotesRuntime"), .copy("Samples"), .copy("Labels.json"), .copy("run-note.py"),
                                      .process("Notes.xcassets"), .copy("Reicon-LICENSE.txt")]),
        .testTarget(name: "MarkdownEditorTests", dependencies: ["MarkdownEditor"])
    ]
)
