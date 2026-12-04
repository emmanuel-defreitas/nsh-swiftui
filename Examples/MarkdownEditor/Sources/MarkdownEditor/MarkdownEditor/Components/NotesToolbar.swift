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
                        if model.canvasFill != nil {
                            Button("Fill", systemImage: "paintpalette.fill") {
                                model.canvasCommand("picker", value: "")
                            }.help("Choose fill color")
                        }
                        Rectangle().fill(.separator).frame(width: 1, height: 16).accessibilityHidden(true)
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
                ToolbarItem(id: "markdown.tools", placement: .principal) {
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
                        Rectangle().fill(.separator).frame(width: 1, height: 16).accessibilityHidden(true)
                        Toggle("Markdown", systemImage: "sidebar.right",
                               isOn: Binding(get: { model.markdownVisible }, set: model.setMarkdownVisible))
                            .help("Show Markdown source")
                    }
                }
            }
                // code tools
            if note.type == .code {
                ToolbarItem(id: "code.tools", placement: .principal) {
                    ControlGroup {
                        Button("Run", systemImage: "play.fill") { model.execute(.run) }
                            .disabled(model.executing)
                            .help("Run this code note locally")
                        Button("Test", systemImage: "checkmark.diamond") { model.execute(.test) }
                            .disabled(model.executing)
                            .help("Test this code note locally")
                        Rectangle().fill(.separator).frame(width: 1, height: 16).accessibilityHidden(true)
                        Toggle("Console", systemImage: "terminal",
                               isOn: Binding(get: { model.consoleVisible }, set: { _ in model.toggleConsole() }))
                            .help("Show console")
                    }
                    .disabled(!model.ready || model.busy)
                }
            }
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
                    Button("Save", systemImage: "square.and.arrow.down") { model.save() }
                        .disabled(note.deletedAt != nil)
                    Button("Export", systemImage: "arrow.down.doc") { model.exportNote() }
                    if note.type == .canvas {
                        ShareLink(item: CanvasFile(title: note.title, document: note.content?.document ?? "[]"),
                                  preview: SharePreview(note.title)) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                    } else {
                        ShareLink(item: note.plainText, subject: Text(note.title)) {
                            Label("Share", systemImage: "square.and.arrow.up")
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


private struct CanvasFile: Transferable {
    let title: String
    let document: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { Data($0.document.utf8) }
            .suggestedFileName { $0.title + ".json" }
    }
}
