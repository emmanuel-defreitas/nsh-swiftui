# Notes

The macOS example has a folder sidebar, a date-grouped note list and a Native Shell editor. Rich notes, code notes and canvases save automatically in the same local library. The Examples folder includes an orchard field guide, a JavaScript harvest ledger, an editable canvas guide, and the [NSH architecture article](https://nsh.dev/docs/architecture.md).

## Run

From the repository root, with Xcode, Tuist, Rust and NSH 0.7.1 installed:

```sh
rtk make markdown-editor-run
```

Use `rtk make markdown-editor-build` for a build without launching. Preparation verifies the pinned NSH gallery sources, builds the rich editor module and compiles the app’s bundled Rust runtime for the current Mac.

## Edit and organize

1. Use the folder button to create a local folder. Choose **File → Note** to compose there. Right-click a note in the list and choose **Move**. The trailing toolbar menu contains **Save**, **Export**, and **Share**.
2. Use the toolbar to format text, insert a checklist or table, add a link, or highlight a selection. The **Text Style** menu previews body and heading styles. **Insert Component** adds blocks or an image from a local file. Use **Markdown** to show or hide the source. Drag the vertical divider to resize the live Markdown source on the right. Pasting a web address over selected text turns the selection into a link.
3. Choose **File → Code Note** to edit source in the Rust implementation of the NSH Editor. The floating file-format menu uses Reicon icons. Drag the divider above **Console output** to resize the syntax diagnostics and save status. **Run** executes the current note locally. **Test** uses Node’s test runner, Python unittest, Rust’s test harness, or SwiftPM tests. For JSON, Run formats the document and Test validates it. The console displays output and exit status. **Console** toggles the pane. Use **View → Customize Toolbar** to rearrange the editor controls. **Code Notes** collects code notes from all folders.
4. Choose **Note ▾ → Canvas** above the note list or select **Canvas** in the format menu to draw with the Rust NSH Canvas. Use **Shape** to place a shape, **Border** to change its outline and the **Add Text Annotation** or **Add Sticky Note** toolbar buttons to write on the board. Select an object and drag a corner to resize it. Use **Fill** next to **Border** for its background color. Double-click a sticky note or text box to type in place. Drag objects to move them or draw on the empty board. Undo and redo cover drawing and object edits. Double-click a component link on the guide to open its documentation.
5. Press **⌘F** to search the selected folder by title or content. Right-clicking a note and choosing **Remove** keeps a recoverable copy. Select the note in **Recently Deleted** and right-click it and choose **Restore** to return it to its folder.

The archive lives in `~/Library/Application Support/dev.nshui.examples.GalleryNotebook/Notes.json`. Set `NSH_NOTES_DIRECTORY` to use a separate directory. The app snapshots the outgoing editor before switching notes. **File → Save** also saves explicitly.

## Verify the host/editor bridge

After building the example:

```sh
rtk env NSHUI_TEST_NATIVE=1 swift test --package-path Examples/MarkdownEditor --filter NotesTests
```

The rich editor advertises blocks through `editor.ready`. The toolbar sends `editor.insert` and holds typing until the editor acknowledges its new selection. Both editors publish `editor.changed` and answer `editor.save` with their document and selection. Rich notes store the structured document. Code notes store source text, language and cursor positions.

The Architecture sample adapts the published Markdown for the rich editor and links to the original diagram. The canvas guide uses the NSH design reference for its palette and typography. [Architecture](https://nsh.dev/docs/architecture.md) · [Design reference](https://github.com/longbridge/nsh/blob/main/website/DESIGN.md) · [Apache-2.0 license](https://github.com/longbridge/nsh/blob/main/LICENSE-APACHE)
