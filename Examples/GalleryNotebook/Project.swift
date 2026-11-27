import ProjectDescription

// Gallery Notebook as a generated Xcode project. Generate it from the repository
// root with `make gallery-project`; the SwiftPM manifest beside this file still
// works with `swift run` for quick checks.
let project = Project(
    name: "GalleryNotebook",
    // NSHUI is this repository's root package. Reference it as a native Xcode local
    // package: going through Tuist/Package.swift would generate NSHUI.xcodeproj and
    // Derived/ inside the library's own checkout.
    packages: [.package(path: "../..")],
    settings: .settings(base: [
        // Package.swift uses tools 5.10, so the sources build in the Swift 5 language mode.
        "SWIFT_VERSION": "5.0",
        // NSHUI dlopens the locally built, ad-hoc-signed bridge from
        // ~/Library/Application Support/NSHUI. Library validation would reject it.
        "ENABLE_HARDENED_RUNTIME": "NO",
    ]),
    targets: [
        .target(
            name: "GalleryNotebook",
            destinations: .macOS,
            product: .app,
            bundleId: "dev.nshui.examples.GalleryNotebook",
            deploymentTargets: .macOS("14.0"),
            infoPlist: .extendingDefault(with: [
                "CFBundleDisplayName": "Gallery Notebook",
                "LSApplicationCategoryType": "public.app-category.developer-tools",
                // Tuist's macOS default names a Main storyboard; this SwiftUI app has none.
                "NSMainStoryboardFile": "",
            ]),
            // Globs rather than a buildable folder: a synchronized folder would flatten
            // GalleryModule into the bundle root, but NSHBundle loads it as a directory.
            sources: ["Sources/GalleryNotebook/**/*.swift"],
            resources: [
                .folderReference(path: "Sources/GalleryNotebook/GalleryModule"),
                "Sources/GalleryNotebook/Labels.json",
            ],
            dependencies: [.package(product: "NSHUI")],
            metadata: .metadata(tags: ["tag:example:gallery", "tag:layer:app"])
        ),
    ]
)
