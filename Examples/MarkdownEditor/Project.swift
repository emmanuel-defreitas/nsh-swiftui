import ProjectDescription

// MarkdownEditor as a generated Xcode project. Generate it from the repository
// root with `make markdown-editor-project`; the SwiftPM manifest beside this file still
// works with `swift run` for quick checks.
let project = Project(
    name: "MarkdownEditor",
    // NSHUI is this repository's root package. Reference it as a native Xcode local
    // package: going through Tuist/Package.swift would generate NSHUI.xcodeproj and
    // Derived/ inside the library's own checkout.
    packages: [.package(path: "../..")],
    settings: .settings(base: [
        // Package.swift uses tools 5.10, so the sources build in the Swift 5 language mode.
        "SWIFT_VERSION": "5.0",

        // The example loads its locally built, ad-hoc-signed NotesRuntime resource.
        "ENABLE_HARDENED_RUNTIME": "NO",
        "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
    ]),

    targets: [
        .target(
            name: "MarkdownEditor",
            destinations: .macOS,
            product: .app,
            bundleId: "dev.nshui.examples.GalleryNotebook",
            deploymentTargets: .macOS("14.0"),
            infoPlist: .extendingDefault(with: [
                "CFBundleDisplayName": "Notes",
                "CFBundleName": "Notes",
                "LSApplicationCategoryType": "public.app-category.productivity",
                // Tuist's macOS default names a Main storyboard; this SwiftUI app has none.
                "NSMainStoryboardFile": "",
            ]),
            // Globs rather than a buildable folder: a synchronized folder would flatten
            // GalleryModule into the bundle root, but NSHBundle loads it as a directory.
            sources: ["Sources/MarkdownEditor/**/*.swift"],
            resources: [
                .folderReference(path: "Sources/MarkdownEditor/GalleryModule"),
                .folderReference(path: "Sources/MarkdownEditor/NotesRuntime"),
                .folderReference(path: "Sources/MarkdownEditor/Samples"),
                "Sources/MarkdownEditor/Labels.json",
                "Sources/MarkdownEditor/run-note.py",
                "Sources/MarkdownEditor/Notes.xcassets",
                "Sources/MarkdownEditor/Reicon-LICENSE.txt",
            ],
            dependencies: [.package(product: "NSHUI")],
            metadata: .metadata(tags: ["tag:example:gallery", "tag:layer:app"])
        ),
    ]
)
