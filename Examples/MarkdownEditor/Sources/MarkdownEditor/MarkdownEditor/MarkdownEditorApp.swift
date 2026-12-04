import AppKit
import SwiftUI

@main
struct MarkdownEditorApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) private var delegate
    @State private var model: EditorView.ViewModel?
    @State private var failure: String?

    final class Delegate: NSObject, NSApplicationDelegate {
        func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

        func applicationDidFinishLaunching(_ notification: Notification) {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    var body: some Scene {
        Window("Notes", id: "notes") {
            Group {
                if let model {
                    NavigationSplitView {
                        Sidebar(model: model)
                    } content: {
                        NoteList(model: model)
                    } detail: {
                        EditorView(model: model)
                    }
                    .tint(NotesTheme.citrus)
                    //.toolbarBackground(NotesTheme.chrome, for: .windowToolbar)
                    .toolbarBackground(.hidden, for: .windowToolbar)
                    .navigationSplitViewStyle(.balanced)
                } else if let failure {
                    ContentUnavailableView("Couldn’t Open Notes", systemImage: "exclamationmark.triangle",
                                           description: Text(failure))
                } else {
                    ProgressView()
                }
            }
            .frame(minWidth: 880, minHeight: 440)
            .task {
                guard model == nil, failure == nil else { return }
                do { model = try EditorView.ViewModel() } catch { failure = error.localizedDescription }
            }
        }
        .windowToolbarStyle(.unified(showsTitle: true))
        .defaultSize(width: 1250, height: 720)
        .commands {
            CommandGroup(replacing: .toolbar) {
                Button("Customize Toolbar…") { model?.customizeToolbar() }
            }
            CommandGroup(replacing: .newItem) {
                Button("New Note") { model?.create(language: nil) }
                    .keyboardShortcut("n")
                    .disabled(model?.canCreate != true)
            }
            CommandGroup(after: .newItem) {
                Button("New Canvas") { model?.create(language: .canvas) }
                    .disabled(model?.canCreate != true)
                Button("New Code Note") { model?.create(language: .rust) }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                    .disabled(model?.canCreate != true)
            }
            CommandGroup(after: .textEditing) {
                Button("Search Notes") {
                    if let field = model?.searchField { field.window?.makeFirstResponder(field) }
                }.keyboardShortcut("f")
            }
            CommandGroup(replacing: .saveItem) {
                Button("Save Note") { model?.save() }
                    .keyboardShortcut("s")
                    .disabled(model?.ready != true || model?.busy == true)
            }
        }
    }
}
