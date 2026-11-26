# Gallery Notebook

Open two examples from the Native Shell Gallery inside one macOS SwiftUI window. SwiftUI owns the navigation sidebar, title, editing controls and photo detail sheet. The embedded NSH views run the gallery's block editor and recycled photo list using the AppKit renderer.

## Run it

Install NSH 0.7.1, Rust and the Xcode command-line tools. From the repository root, run:

```sh
make nshui-setup
make nshui-gallery
```

Rebuild the bridge once if you previously installed the dashboard-only version. The setup target enables the rich editor and registers the native component set. The gallery target verifies the pinned upstream sources, compiles the two examples, and caches twelve SpaceX images from the gallery's original URLs on the first run. Subsequent builds reuse those files. The Swift package contains neither the CLI nor a compiled runtime.

## Capture a walkthrough

1. In **Block editor**, click a task checkbox. SwiftUI shows **Edited** beside the title. Click **Undo** in the window toolbar to restore the initial document.
2. Put the caret in a paragraph and choose **Heading** or **Bulleted list** in the native toolbar. Type `/` on a new line to open the editor's own block menu.
3. Select **Photos** in the SwiftUI sidebar. Click **Ridge 0001** in the embedded gallery to open its image and metadata in a native sheet. Choose **Done** to dismiss it.
4. Switch back to **Block editor**. The editor stays mounted while you browse, preserving your draft and undo history for the life of the window. Closing the window discards the draft.

[Watch the recorded walkthrough](../../Media/gallery-notebook.mp4) · [Editor screenshot](../../Media/gallery-editor.png) · [Photos screenshot](../../Media/gallery-photos.png)

To record your own window on macOS 15 or later, run this from the repository root with Gallery Notebook open. Allow Screen Recording for the terminal and choose a new output filename.

```sh
swift Packages/NSHUI/Examples/Directory/capture.swift "$(pgrep -nx GalleryNotebook)" ~/Desktop/gallery-notebook.mp4 15
```

## Source and appearance

The demo builds the original **Block editor** and **Photos** components at NSH v0.7.1. A small patch connects editing commands, document-change notifications and photo selection to the host. The embedded module uses the upstream gallery theme. The SwiftUI controls use the same primary color in each appearance, **#C6EF6A** in light and **#C4EC6A** in dark, with the gallery's **#13160C** ink on green. The host's UI strings come from the repository's English catalog. The upstream demos retain their own labels and sample document.

The image lookup uses the upstream SpaceX photo map. The launcher downloads image files into a local build cache and copies them into the local demo's resources, so the mounted module needs only two named host events. The source package doesn't redistribute the original JPEGs. The upstream license is copied into the generated module.

[SwiftUI host](Sources/GalleryNotebook/Notebook.swift) · [Host integration patch](Module/host.patch) · [Official block editor](https://github.com/longbridge/nsh/blob/v0.7.1/examples/gallery/demos/BlockEditorDemo.tsx) · [Official Photos](https://github.com/longbridge/nsh/blob/v0.7.1/examples/gallery/demos/Photos.tsx) · [Gallery theme](https://github.com/longbridge/nsh/blob/v0.7.1/examples/nsh-gallery-ui/theme.json)
