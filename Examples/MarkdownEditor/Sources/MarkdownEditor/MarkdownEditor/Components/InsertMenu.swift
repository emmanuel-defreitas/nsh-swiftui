import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// AppKit can route typing to the window during a menu item's dismissal animation,
/// before its action runs. Hold those key events until the editor confirms its new selection.
struct InsertMenu: NSViewRepresentable {
    let model: EditorView.ViewModel

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeNSView(context: Context) -> NSButton {
        let image = NSImage(systemSymbolName: "square.on.circle", accessibilityDescription: nil)!
        let button = NSButton(image: image, target: context.coordinator, action: #selector(Coordinator.open(_:)))
        button.bezelStyle = .circular
        button.setAccessibilityLabel("Insert Component")
        button.setAccessibilityRole(.menuButton)
        return button
    }

    func updateNSView(_ button: NSButton, context: Context) {
        button.isEnabled = !model.busy && !model.components.isEmpty
    }

    @MainActor
    final class Coordinator: NSObject {
        let model: EditorView.ViewModel
        private var choice: Editor_Contract.Component?
        private var isOpen = false

        init(model: EditorView.ViewModel) { self.model = model }

        @objc func open(_ button: NSButton) {
            guard !isOpen, let window = button.window else { return }
            let session = model.editor
            let menu = NSMenu()
            let blocks = model.components.filter { component in
                !Format.textStyles.contains { $0.rawValue == component.id }
            }
            for group in ["Lists", "Insert"] {
                let components = blocks.filter { ($0.group == "Lists") == (group == "Lists") }
                guard !components.isEmpty else { continue }
                menu.addItem(.sectionHeader(title: group))
                for component in components {
                    let item = menu.addItem(withTitle: component.title, action: #selector(pick(_:)), keyEquivalent: "")
                    item.target = self
                    item.representedObject = component
                    item.image = NSImage(systemSymbolName: component.symbol, accessibilityDescription: nil)
                    if #available(macOS 27, *) { item.preferredImageVisibility = .visible }
                }
            }

            guard let input = PendingInput(in: window) else { return }
            isOpen = true
            choice = nil
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.minY), in: button)
            guard let choice else {
                input.finish()
                isOpen = false
                return
            }

            var imageURL: URL?
            if choice.id == "image" {
                let panel = NSOpenPanel()
                panel.allowedContentTypes = [.image]
                panel.prompt = "Insert"
                guard panel.runModal() == .OK, let url = panel.url else {
                    input.finish()
                    isOpen = false
                    return
                }
                imageURL = url
            }

            Task {
                defer { isOpen = false }
                guard model.editor === session else { return }
                do {
                    try await input.holdKeys { try await model.insert(choice, imageURL: imageURL) }
                } catch { model.failure = error.localizedDescription }
                if model.editor === session { input.finish() }
            }
        }

        @objc private func pick(_ item: NSMenuItem) {
            choice = item.representedObject as? Editor_Contract.Component
        }
    }

    @MainActor
    final class PendingInput: NSResponder {
        private let window: NSWindow
        private let previous: NSResponder?
        private var keys: [NSEvent] = []

        init?(in window: NSWindow) {
            self.window = window
            previous = window.firstResponder
            super.init()
            guard window.makeFirstResponder(self) else { return nil }
        }

        required init?(coder: NSCoder) { nil }
        override var acceptsFirstResponder: Bool { true }
        override func keyDown(with event: NSEvent) { keys.append(event) }
        override func keyUp(with event: NSEvent) { keys.append(event) }

        // The renderer can reclaim first responder before its reply reaches Swift.
        // Keep later window keys behind the ones already held during menu tracking.
        func holdKeys(until apply: () async throws -> Void) async rethrows {
            let monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { event in
                guard event.window === self.window else { return event }
                self.keys.append(event)
                return nil
            }
            defer { if let monitor { NSEvent.removeMonitor(monitor) } }
            try await apply()
        }

        func finish() {
            if window.firstResponder === self { window.makeFirstResponder(previous) }
            for event in keys { window.sendEvent(event) }
            keys.removeAll()
        }
    }
}

private extension Editor_Contract.Component {
    var symbol: String {
        switch id {
        case "quote": "text.quote"
        case "bullet": "list.bullet"
        case "numbered": "list.number"
        case "todo": "checklist"
        case "code": "chevron.left.forwardslash.chevron.right"
        case "divider": "minus"
        case "callout": "text.bubble"
        case "columns": "rectangle.split.2x1"
        case "toggle": "chevron.right"
        case "table": "tablecells"
        case "image": "photo"
        default: "square.on.circle"
        }
    }
}
