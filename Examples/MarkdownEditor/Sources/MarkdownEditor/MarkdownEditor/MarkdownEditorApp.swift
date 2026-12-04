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
                Button("Customize Toolbar…", systemImage: "slider.horizontal.3") { model?.customizeToolbar() }
                    .labelStyle(.titleAndIcon)
            }
            CommandGroup(replacing: .newItem) {
                Button("Note", systemImage: "note.text") { model?.create(language: nil) }
                    .keyboardShortcut("n")
                    .labelStyle(.titleAndIcon)
                    .disabled(model?.canCreate != true)
            }
            CommandGroup(after: .newItem) {
                Button("Canvas", systemImage: "pencil.and.scribble") { model?.create(language: .canvas) }
                    .labelStyle(.titleAndIcon)
                    .disabled(model?.canCreate != true)
                Button("Code Note", systemImage: "chevron.left.forwardslash.chevron.right") { model?.create(language: .rust) }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                    .labelStyle(.titleAndIcon)
                    .disabled(model?.canCreate != true)
            }
            CommandGroup(after: .textEditing) {
                Button("Find Notes", systemImage: "magnifyingglass") {
                    model?.findingNotes = true
                    if let field = model?.searchField { field.window?.makeFirstResponder(field) }
                }.labelStyle(.titleAndIcon).keyboardShortcut("f")
            }
            CommandGroup(replacing: .saveItem) {
                Button("Save", systemImage: "square.and.arrow.down") { model?.save() }
                    .labelStyle(.titleAndIcon)
                    .keyboardShortcut("s")
                    .disabled(model?.ready != true || model?.busy == true)
            }
        }
    }
}
