import AppKit
import SwiftUI

struct NotesSearchField: NSViewRepresentable {
    let model: EditorView.ViewModel

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.placeholderString = "Search"
        field.setAccessibilityLabel("Search notes")
        field.sendsSearchStringImmediately = true
        field.target = context.coordinator
        field.action = #selector(Coordinator.search(_:))
        field.delegate = context.coordinator
        model.searchField = field
        DispatchQueue.main.async { field.window?.makeFirstResponder(field) }
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        if field.stringValue != model.search { field.stringValue = model.search }
    }

    @MainActor
    final class Coordinator: NSObject, NSSearchFieldDelegate {
        let model: EditorView.ViewModel
        init(model: EditorView.ViewModel) { self.model = model }
        @objc func search(_ field: NSSearchField) { model.setSearch(field.stringValue) }
        func controlTextDidChange(_ notification: Notification) {
            if let field = notification.object as? NSSearchField { search(field) }
        }
    }
}
