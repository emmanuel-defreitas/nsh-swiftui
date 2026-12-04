import SwiftUI
import UniformTypeIdentifiers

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
                ToolbarItem(id: "canvas.insert") {
                    ControlGroup {
                        Button("Add Sticky Note", systemImage: "note.text.badge.plus") {
                            model.canvasCommand("sticky", value: "")
                        }.help("Add Sticky Note")
                        Button("Add Text Annotation", systemImage: "text.bubble") {
                            model.canvasCommand("text", value: "")
                        }.help("Add Text Annotation")
                    }
                    .id(note.id)
                    .disabled(!model.ready || model.busy)
                }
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
                        insertButton("callout", title: "Annotation", symbol: "text.bubble")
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


        ToolbarItem(id: "more", placement: .primaryAction) {
            Menu {
                if let note = model.activeNote {
                    Button("Save Note", systemImage: "square.and.arrow.down") { model.save() }
                        .disabled(note.deletedAt != nil)
                    Button("Export…", systemImage: "arrow.down.doc") { model.exportNote() }
                    if note.type == .canvas {
                        ShareLink(item: CanvasFile(title: note.title, document: note.content?.document ?? "[]"),
                                  preview: SharePreview(note.title)) {
                            Label("Share…", systemImage: "square.and.arrow.up")
                        }
                    } else {
                        ShareLink(item: note.plainText, subject: Text(note.title)) {
                            Label("Share…", systemImage: "square.and.arrow.up")
                        }
                        .disabled(note.plainText.isEmpty)
                    }
                }
            } label: { Label("Document Actions", systemImage: "ellipsis.circle") }
            .help("Save, export, or share this document")
            .disabled(model.activeNote == nil || !model.ready || model.busy)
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

private struct CanvasFile: Transferable {
    let title: String
    let document: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { Data($0.document.utf8) }
            .suggestedFileName { $0.title + ".json" }
    }
}
