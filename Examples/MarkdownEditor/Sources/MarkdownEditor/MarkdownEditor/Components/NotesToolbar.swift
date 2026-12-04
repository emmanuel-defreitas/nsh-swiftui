import SwiftUI

struct NotesToolbar: CustomizableToolbarContent {
    let model: EditorView.ViewModel



    var body: some CustomizableToolbarContent {

        if let note = model.activeNote, note.deletedAt == nil {
                // canvas tool
            if note.type == .canvas {
                ToolbarItem(id: "canvas.tools", placement: .principal) {
                    ControlGroup {
                        Button("Rounded Rectangle", systemImage: "rectangle") { model.canvasCommand("shape", value: "rectangle") }
                        Button("Circle", systemImage: "circle") { model.canvasCommand("shape", value: "circle") }
                        Button("Diamond", systemImage: "diamond") { model.canvasCommand("shape", value: "diamond") }

                        Menu {
                            Button("No Border") { model.canvasCommand("border", value: "none") }
                            Button("Thin Border") { model.canvasCommand("border", value: "thin") }
                            Button("Thick Border") { model.canvasCommand("border", value: "thick") }
                        } label: { Label("Border", systemImage: "lineweight") }
                            .help("Set the border for the selected shape and new shapes")
                        CanvasFillPicker(model: model).id(note.id)
                    }
                }
                ToolbarItem(id: "canvas.insert") { CanvasInsertMenu(model: model).id(note.id) }
            }
                // markdown tools
            if note.type == .note {
                ToolbarItem(id: "markdown.tools") {
                    ControlGroup {
                        Menu { FormatMenu(model: model) } label: { Label("Format", systemImage: "textformat") }
                        insertButton("todo", title: "Checklist", symbol: "checklist")
                        insertButton("table", title: "Table", symbol: "tablecells")
                        Button { model.format(.link) } label: { Label("Add Link", systemImage: "link") }
                            .disabled(!model.allows("link")).help("Add Link (⌘K)")
                        Button { model.format(.highlight) } label: { Label("Highlight", systemImage: "highlighter") }
                            .disabled(!model.allows("highlight")).help("Highlight selection")
                        InsertMenu(model: model).help("Insert component").disabled(model.components.isEmpty || model.busy)
                    }
                }
            }
                // code tools
            if note.type == .code || note.type == .note {
                ToolbarItem(id: "search") {
                    NotesSearchField(model: model)
                        .frame(minWidth: 95, idealWidth: 180, maxWidth: 250)
                }
            }
        }


        if let note = model.activeNote, !note.plainText.isEmpty {
            ToolbarItem(id: "share") {
                ShareLink(item: note.plainText, subject: Text(note.title)) { Label("Share Note", systemImage: "square.and.arrow.up") }
            }
        }
        ToolbarItem(id: "more") {
            Menu {
                Button("New Code Note", systemImage: "chevron.left.forwardslash.chevron.right") { model.create(language: .rust) }
                    .disabled(!model.canCreate)
                Button("New Canvas", systemImage: "pencil.and.scribble") { model.create(language: .canvas) }
                    .disabled(!model.canCreate)
                if let note = model.activeNote {
                    Divider()
                    if note.deletedAt == nil {
                        Menu("Move to Folder") {
                            Button("Notes") { model.move(to: nil) }
                            ForEach(model.library.folders) { folder in
                                Button(folder.name) { model.move(to: folder.id) }
                            }
                        }
                        Button("Move to Recently Deleted", systemImage: "trash") { model.toggleTrash() }
                    } else {
                        Button("Restore Note", systemImage: "arrow.uturn.backward") { model.toggleTrash() }
                    }
                }
            } label: { Label("More", systemImage: "ellipsis.circle") }.help("More actions")
        }
    }

    private func insertButton(_ id: String, title: String, symbol: String) -> some View {
        let component = model.components.first { $0.id == id }
        return Button {
            guard let component, let window = model.menuAnchor?.window,
                  let input = InsertMenu.PendingInput(in: window) else { return }
            let session = model.editor
            Task {
                guard model.editor === session else { return }
                do { try await input.holdKeys { try await model.insert(component) } }
                catch { model.failure = error.localizedDescription }
                if model.editor === session { input.finish() }
            }
        } label: { Label(title, systemImage: symbol) }
        .disabled(component == nil || model.busy).help("Insert \(title.lowercased())")
    }
}


private struct CanvasFillPicker: View {
    let model: EditorView.ViewModel

    @State private var showingColors = false
    private static let swatches = [
        ("Citrus", 0xb6d987), ("Sky", 0x74c5eb), ("Lilac", 0xceb7f4),
        ("Butter", 0xffe696), ("Coral", 0xed8768), ("Slate", 0x485569),
    ]

    private func color(_ rgb: Int) -> Color {
        Color(.sRGB, red: Double((rgb >> 16) & 255) / 255,
              green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }

    private func apply(_ rgb: Int) {
        guard model.canvasFill != nil else { return }
        model.canvasCommand("fill", value: String(format: "%06X", rgb))
    }

    var body: some View {
        Button { showingColors.toggle() } label: {
            Label {
                Text("Fill")
            } icon: {
                Image(systemName: "paintpalette.fill")
                    .foregroundStyle(model.canvasFill.map(color) ?? .secondary)
            }
        }
        .accessibilityLabel("Fill color")
        .help("Change the selected object’s fill color")
        .disabled(model.canvasFill == nil)
        .popover(isPresented: $showingColors) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 7) {
                    ForEach(Self.swatches, id: \.0) { name, rgb in
                        Button {
                            apply(rgb)
                            showingColors = false
                        } label: {
                            Circle().fill(color(rgb)).frame(width: 22, height: 22)
                                .overlay(Circle().strokeBorder(.primary.opacity(0.25)))
                        }
                        .buttonStyle(.plain).accessibilityLabel(name).help(name)
                    }
                }
                ColorPicker("Custom color", selection: Binding(get: {
                    color(model.canvasFill ?? 0xffffff)
                }, set: { value in
                    guard let srgb = NSColor(value).usingColorSpace(.sRGB) else { return }
                    let channels = [srgb.redComponent, srgb.greenComponent, srgb.blueComponent]
                    apply(channels.reduce(0) { ($0 << 8) | Int((min(1, max(0, $1)) * 255).rounded()) })
                }), supportsOpacity: false)
            }
            .padding(12)
        }
    }
}

private struct CanvasInsertMenu: View {
    let model: EditorView.ViewModel
    @State private var sticky = false
    @State private var showingText = false
    @State private var text = ""

    var body: some View {
        Menu {
            Button("Text Box", systemImage: "textformat") { compose(sticky: false) }
            Button("Sticky Note", systemImage: "note") { compose(sticky: true) }
        } label: { Label("Insert", systemImage: "plus.square.on.square") }
        .alert(sticky ? "Insert Sticky Note" : "Insert Text Box", isPresented: $showingText) {
            TextField("Text", text: $text)
            Button("Cancel", role: .cancel) {}
            Button("Insert") { model.canvasCommand(sticky ? "sticky" : "text", value: text) }
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private func compose(sticky: Bool) {
        self.sticky = sticky
        text = ""
        showingText = true
    }
}
