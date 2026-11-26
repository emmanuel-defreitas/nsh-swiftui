# Field Guide

Open a SwiftUI national park directory from the repository root:

~~~sh
make nshui-field-guide
~~~

The launch command builds a local GPUI adapter with Cargo and runs the SwiftPM app. Install Xcode, Rust with Cargo and Python 3 first. The compiled park module and its five photographs are included. To edit the module, install NSH 0.7.1 and run `Examples/Directory/rebuild-module.sh` from the package directory.

## Record the interaction

1. Start with **All Parks** and **Yosemite** selected. Click **Zion** in the middle column.
2. Click the bookmark in the macOS toolbar, then **Saved** in the library. The list now contains the saved park.
3. Return to **All Parks**, select **Grand Teton**, then click **ⓘ**. Its popover identifies the SwiftUI and GPUI regions.

On macOS 15 or later, the included ScreenCaptureKit script records just the selected app window and its child windows, including the popover. Allow Screen Recording for the terminal you use. Run from this example's directory with Field Guide open:

~~~sh
swift capture.swift "$(pgrep -nx Directory)" ~/Desktop/field-guide.mp4 15
~~~

Choose a new output filename for each take. For a still image, use macOS Window Capture (Shift–Command–4, then Space). [Full-resolution screenshot](../../Media/field-guide.png)

## How the panes work

SwiftUI owns the window, sidebar collection selection, bookmarks and toolbar. NSHUI mounts two independent sessions of the same NSH module. The first receives a list argument and the second a detail argument. A thumbnail press emits a typed park selection. The SwiftUI window model updates its selection, then sends a display command to both panes. Each window keeps its own selection and bookmarks during that session.

The example selects its own locally built bridge using `NSHUI_BRIDGE_PATH`. NSH's GPUI backend creates an inline AppView for each session. Each has a GPUI-owned hidden backing window for its lifetime. The visible Metal-backed NSViews are children of the SwiftUI split view. Two pinned GPUI patches enter the existing AppKit event loop and adapt view sizing, visibility and pointer coordinates. The standard NSHUI adapter continues to use NSH's AppKit backend. The example currently handles local photo assets and host events; other GPUI interactions such as text editing, drag-and-drop and accessibility navigation need separate validation.

[SwiftUI host](Sources/Directory/Directory.swift) · [NSH module](Module/App.tsx) · [Renderer adapter](Renderer/src/lib.rs) · [Photo credits](Photography.md)
