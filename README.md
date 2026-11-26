# NSHUI for macOS

Embed a compiled Native Shell module as a child view in a SwiftUI window. SwiftUI owns navigation, toolbars and window state. Each embedded pane runs its own module instance and exchanges typed events and commands with Swift. One bundle can power several panes with different startup arguments.

## 1. Add NSHUI to your app

1. Install Xcode, Python 3, Rust with Cargo and the **NSH 0.7.1** CLI. From this repository, run `make nshui-setup` once to build the local AppKit adapter. The Swift package targets macOS 14+. This setup has been verified on Apple Silicon. [Native Shell](https://github.com/longbridge/nsh#readme) · [Rust](https://rustup.rs/)
2. In Xcode, select **File → Add Package Dependencies → Add Local**, choose `Packages/NSHUI`, and add the **NSHUI** product to your app. For a SwiftPM host, add `.package(path: "../path/to/NSHUI")` and `.product(name: "NSHUI", package: "NSHUI")`.
3. Build your NSH module and copy its output folder into your app resources. For a SwiftPM target, use `resources: [.copy("Resources/MetricModule")]`.

~~~sh
nsh build MyModule --release --out Sources/MyApp/Resources/MetricModule
~~~

NSHUI ships as source. The CLI builds module resources on the developer's Mac. The one-time adapter build gives the SwiftUI process a native library it can load to create an inline view. [Setup and installation details](Sources/NSHUI/NSHUI.docc/Setup.md)

## 2. Mount a module and handle a click

Define the startup arguments and the event your module emits:

~~~swift
import NSHUI
import SwiftUI

enum Metrics: NSHContract {
    struct Arguments: Encodable { let region: String }
    struct Selection: Codable { let id: String }
    static let selected = NSHEvent<Metrics, Selection>("metric.selected")
}
~~~

Create a session once in your window model. Use `.module` for resources owned by a Swift package and `.main` for resources copied into an Xcode app:

~~~swift
let module = try NSHBundle<Metrics>(resource: "MetricModule", in: .module)
let west = try module.makeSession(arguments: .init(region: "west"))
~~~

The module reads `host.params.region` on startup. A call to `host.post("metric.selected", { id: "orders" })` delivers a decoded Swift value to the matching view. Declare that event name in the module's `nsh.json` under `capabilities.host`.

~~~swift
struct MetricPane: View {
    let session: NSHSession<Metrics>
    @State private var selectedID: String?

    var body: some View {
        NSHView(session: session)
            .on(Metrics.selected) { selectedID = $0.id }
            .toolbar { if let selectedID { Text(selectedID) } }
    }
}
~~~

## 3. Try the Native Shell Gallery in SwiftUI

![SwiftUI navigation and editing controls around the NSH Gallery block editor](Media/gallery-editor.png)

After the one-time setup, run the demo from the repository root.

```sh
make nshui-gallery
```

Click a task in the embedded **Block editor**, then **Undo** in the SwiftUI toolbar. Switch to **Photos** and click **Ridge 0001** to open a SwiftUI detail sheet. Both views run the actual NSH Gallery components through the AppKit adapter. The sidebar, toolbar and sheet share the gallery's light and dark citrus greens. [Watch the walkthrough](Media/gallery-notebook.mp4) · [Photos screenshot](Media/gallery-photos.png) · [Source, setup and capture guide](Examples/GalleryNotebook/README.md)

### Field Guide with the GPUI renderer

![Field Guide with a native SwiftUI library sidebar and two GPUI-rendered park panes](Media/field-guide.png)

From the repository root:

~~~sh
make nshui-field-guide
~~~

Select **Zion** in the thumbnail list. Its photograph and field notes appear in the detail pane. Click the native bookmark button, then **Saved** in the sidebar. The **ⓘ** toolbar button identifies the rendering layers on screen.

SwiftUI owns the three-column `NavigationSplitView`, sidebar, dividers, bookmark action and popover. Two NSHUI sessions load the same bundled module with different startup arguments. For this example the local adapter uses NSH's **GPUI backend** to draw both the list and detail into separate Metal-backed child views. The command builds the example-specific adapter from pinned source. The standard NSHUI setup uses AppKit. Photographs are bundled locally. [Record your own walkthrough](Examples/Directory/README.md) · [SwiftUI host](Examples/Directory/Sources/Directory/Directory.swift) · [Embedded module](Examples/Directory/Module/App.tsx) · [Photo credits](Examples/Directory/Photography.md)

For a minimal example of scoped pane-to-pane routing with the standard adapter, run `make nshui-dashboard`. Clicking **Orders** updates the SwiftUI toolbar and sends a command to the sibling NSH pane. [Dashboard source](Examples/Dashboard/Sources/Dashboard/Dashboard.swift)

## Guides and verification

- [Set up a host and pass startup arguments](Sources/NSHUI/NSHUI.docc/Setup.md)
- [Send commands, await replies and extend the view](Sources/NSHUI/NSHUI.docc/Messages.md)
- [Route events and share state within a window](Sources/NSHUI/NSHUI.docc/Scopes.md)

Run `make nshui-docs` to build an Xcode-readable DocC archive, or `make nshui-test` to exercise the installed development bridge. Sandboxed or hardened distribution requires a compatible installation and signing arrangement for the native library.
