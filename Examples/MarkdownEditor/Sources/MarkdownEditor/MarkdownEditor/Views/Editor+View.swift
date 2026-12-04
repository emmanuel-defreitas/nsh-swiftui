import NSHUI
import SwiftUI

struct EditorView: View {
    let model: ViewModel

    var body: some View {
        Group {
            if let note = model.activeNote {
                editor(note)
                    .clipped()
                    .overlay(alignment: .top) {
                        Rectangle()
                            .fill(.regularMaterial)
                            .frame(height: 16)
                            .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
            } else {
                ContentUnavailableView(model.search.isEmpty ? "No Note Selected" : "No Matching Note",
                                       systemImage: model.search.isEmpty ? "note.text" : "magnifyingglass")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(NotesTheme.canvas.ignoresSafeArea())
        .toolbar(id: "notes.editor") { NotesToolbar(model: model) }
        .alert("Notes", isPresented: Binding(get: { model.failure != nil }, set: { if !$0 { model.failure = nil } })) {
            Button("OK") { model.failure = nil }
        } message: { Text(model.failure ?? "") }
    }

    private func editor(_ note: Note) -> some View {
        let session = model.editor
        return ZStack {
            MenuAnchor(model: model)
            NSHView(session: session)
                .on(Editor_Contract.ready) { if model.editor === session { model.mounted($0) } }
                .on(Editor_Contract.history) { if model.editor === session { model.history = $0 } }
                .on(Editor_Contract.canvasSelection) { selection in
                    if model.editor === session { model.canvasSelection = selection }
                }
                .on(Editor_Contract.codePane) { pane in
                    if model.editor === session { model.codePaneHeight = pane.height }
                }
                .on(Editor_Contract.openLink) { if model.editor === session { model.openLink($0.href) } }
                .on(Editor_Contract.fileCommand) { command in
                    guard model.editor === session else { return }
                    switch command.action {
                    case .new: model.create(language: nil)
                    case .newCode: model.create(language: .rust)
                    case .save: model.save()
                    }
                }
                .on(Editor_Contract.changed) { if model.editor === session { model.changed($0, in: note.id) } }
                .on(Editor_Contract.selection) { if model.editor === session { model.selection = $0.selection } }
                .on(Editor_Contract.contextMenu) { if model.editor === session { model.showContextMenu(at: $0) } }
                .onNSHError { model.failure = $0.localizedDescription }
        }
        .overlay(alignment: .topTrailing) {
            if note.deletedAt == nil, let language = note.language, language != .canvas, model.codePaneHeight >= 60 {
                formatButton(language)
                    .padding(.trailing, 14)
                    .offset(y: model.codePaneHeight - 50)
            }
        }
        .overlay(alignment: .topLeading) {
            if note.deletedAt == nil, let selection = model.selection, selection.showsToolbar {
                SelectionBarLayout(rect: selection.rect) {
                    SelectionBar(model: model, selection: selection, tint: NotesTheme.citrus).fixedSize()
                }
            }
        }
    }

    private func formatButton(_ language: CodeLanguage) -> some View {
        FormatButton(language: language, setLanguage: model.setLanguage)
            .fixedSize().padding(.horizontal, 10).frame(height: 34)
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(NotesTheme.citrus.opacity(0.4)).allowsHitTesting(false))
            .shadow(color: .black.opacity(0.16), radius: 4, y: 2)
    }

}
