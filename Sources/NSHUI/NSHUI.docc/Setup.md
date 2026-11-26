# Set up a SwiftUI host

Build your module with the installed NSH CLI and mount it in an existing window.

## Prepare the development Mac

Install Xcode, Python 3, the 0.7.1 NSH CLI and a Rust toolchain compatible with the pinned dependencies (tested with Rust 1.99). From the NSHUI package folder, run:

~~~sh
rtk proxy bash Scripts/install-bridge.sh
~~~

NSH's CLI builds module resources. Its standard installation includes standalone runtimes. The local setup script builds a loadable AppView adapter for the current architecture, applies an inline mounting patch and installs the library under `~/Library/Application Support/NSHUI/0.1/`. NSHUI loads that library when mounting the first view. To use a custom directory, pass it to the script and set `NSHUI_BRIDGE_PATH` to the resulting dylib's absolute filename in your run scheme. Rebuild it after changing the bridge ABI or target architecture.

## Add the dependency and resources

1. Add the local NSHUI package and link its NSHUI product to your app.
2. Run `nsh build MyModule --release --out Sources/MyApp/Resources/MetricModule`.
3. Add `resources: [.copy("Resources/MetricModule")]` to the consuming SwiftPM target. In an Xcode app, copy the folder into the app's resources, preserving its directory structure.
4. Declare the module's contract and keep the session in a main-actor window model.

~~~swift
enum Metrics: NSHContract {
    struct Arguments: Encodable { let region: String }
}

let module = try NSHBundle<Metrics>(resource: "MetricModule", in: .module)
let west = try module.makeSession(arguments: .init(region: "west"))
let east = try module.makeSession(arguments: .init(region: "east"))
~~~

The loader expects `app.json`, `capabilities.json` and `bundle.js` from the CLI. Keep any emitted assets and split chunks beside them. Each arguments value must encode a JSON object. The adapter installs its properties into `host.params` before the first module render. Use commands for subsequent updates.

## Mount each instance once

~~~swift
HSplitView {
    NSHView(session: west)
    NSHView(session: east)
}
~~~

A SwiftUI redraw preserves the session. Removing its view stops the native instance, finishes its streams, and terminates pending requests. Mounting the session again starts a fresh instance using its original arguments. Opening another window should create a new window model and scope. See <doc:Scopes> for replaying host-owned state.

## Diagnose a setup failure

Loading the bundle throws on missing files or invalid metadata. Handle that error when creating the window model. Native mounting failures also appear inside the pane and reach `.onNSHError`. Check the CLI version, installed library path and architecture. The local bridge grants the bundle's declared named host events. This initial API has no host grant for other native capabilities.
