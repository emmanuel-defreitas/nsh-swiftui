import AppKit
import SwiftUI

struct FormatButton: NSViewRepresentable {
    let language: CodeLanguage
    let setLanguage: (CodeLanguage) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(setLanguage: setLanguage) }

    func makeNSView(context: Context) -> NSPopUpButton {
        let button = NSPopUpButton(frame: .zero, pullsDown: false)
        button.isBordered = false
        button.font = .systemFont(ofSize: 12, weight: .medium)
        button.contentTintColor = NSColor(NotesTheme.citrus)
        button.target = context.coordinator
        button.action = #selector(Coordinator.pick(_:))
        button.toolTip = "Change file format"
        button.setAccessibilityLabel("File format")
        for format in CodeLanguage.allCases {
            button.addItem(withTitle: format.title)
            guard let item = button.lastItem else { continue }
            if #available(macOS 27, *) { item.preferredImageVisibility = .visible }
            item.representedObject = format
            item.image = Bundle.notesResources.image(forResource: "file-" + format.rawValue)
        }
        return button
    }

    func updateNSView(_ button: NSPopUpButton, context: Context) {
        context.coordinator.setLanguage = setLanguage
        button.selectItem(withTitle: language.title)
    }

    @MainActor
    final class Coordinator: NSObject {
        var setLanguage: (CodeLanguage) -> Void
        init(setLanguage: @escaping (CodeLanguage) -> Void) { self.setLanguage = setLanguage }

        @objc func pick(_ sender: NSPopUpButton) {
            if let format = sender.selectedItem?.representedObject as? CodeLanguage { setLanguage(format) }
        }
    }
}
