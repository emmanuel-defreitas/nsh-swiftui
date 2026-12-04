import SwiftUI
import NSHUI
import UniformTypeIdentifiers

extension EditorView {
    @MainActor
    @Observable
    final class ViewModel {
        private let bundle: NSHBundle<Editor_Contract>
        private let file: URL
        private(set) var library: NotesLibrary
        private(set) var editor: NSHSession<Editor_Contract>
        var canvasSelection = Editor_Contract.CanvasSelection()
        var history = Editor_Contract.History()
        var codePaneHeight: CGFloat = 0
        private(set) var consoleVisible = true
        private(set) var markdownVisible = true
        private(set) var executing = false
        var selection: Editor_Contract.Selection?
        private(set) var hasSelection = true
        private(set) var ready = false
        private(set) var group = FolderSelection.all
        var findingNotes = false
        private(set) var search = ""
        var components: [Editor_Contract.Component] = []
        var failure: String?
        private(set) var busy = false
        @ObservationIgnored weak var searchField: NSSearchField?
        @ObservationIgnored weak var menuAnchor: NSView?
        @ObservationIgnored private lazy var menuTarget = MenuTarget { [weak self] in self?.send($0) }

        init(file: URL = NotesLibrary.fileURL) throws {
            self.file = file
            guard let runtime = Bundle.notesResources.url(forResource: "NotesRuntime", withExtension: nil) else {
                throw CocoaError(.fileNoSuchFile)
            }
            bundle = try NSHBundle(resource: "GalleryModule", in: .notesResources,
                                   runtimeLibrary: runtime.appendingPathComponent("libnsh_swift_runtime.dylib"))
            let library = try NotesLibrary.open(at: file)
            guard let note = library.notes.first(where: { $0.id == library.selected }) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            self.library = library
            group = note.deletedAt == nil ? .all : .trash
            editor = try bundle.makeSession(arguments: note.arguments)
        }

        func insert(_ component: Editor_Contract.Component, imageURL: URL? = nil) async throws {
            guard !busy else { throw CancellationError() }
            busy = true
            defer { busy = false; reconcile() }
            _ = try await editor.request(Editor_Contract.insert, .init(id: component.id, imageURL: imageURL,
                                                                    alt: imageURL?.deletingPathExtension().lastPathComponent,
                                                                    preview: try imageURL.map(ImagePreview.init(file:))))
        }

        private func writeLibrary(_ next: NotesLibrary) throws {
            func report(_ message: String) {
                guard ready, activeNote?.language != nil else { return }
                try? editor.send(Editor_Contract.saveStatus, .init(message: message))
            }
            do {
                try next.write(to: file)
                report("Saved at " + Date().formatted(date: .omitted, time: .standard))
            } catch {
                report("Save failed · " + error.localizedDescription)
                throw error
            }
        }

        func changed(_ snapshot: Editor_Contract.Snapshot, in id: UUID) {
            guard update(snapshot, in: id) else { return }
            do { try writeLibrary(library) }
            catch { failure = error.localizedDescription }
        }

        private func update(_ snapshot: Editor_Contract.Snapshot, in id: UUID) -> Bool {
            guard let index = library.notes.firstIndex(where: { $0.id == id }),
                  library.notes[index].content != snapshot else { return false }
            if library.notes[index].content?.document != snapshot.document {
                library.notes[index].modified = Date()
            }
            library.notes[index].content = snapshot
            return true
        }

        var activeNote: Note? {
            hasSelection ? library.notes.first { $0.id == library.selected } : nil
        }

        var visibleNotes: [Note] {
            let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
            return library.notes.filter {
                group.includes($0) && (query.isEmpty || $0.title.localizedCaseInsensitiveContains(query)
                                        || $0.plainText.localizedCaseInsensitiveContains(query))
            }.sorted { $0.modified > $1.modified }
        }

        var groupName: String {
            switch group {
            case .all: "All Notes"
            case .notes: "Notes"
            case .code: "Code Notes"
            case .canvases: "Canvases"
            case .trash: "Recently Deleted"
            case .folder(let id): library.name(of: id)
            }
        }

        var canCreate: Bool { !busy && (ready || !hasSelection) && group != .trash }

        func mounted(_ event: Editor_Contract.Ready) {
            components = event.components
            ready = true
            reconcile()
        }

        func setGroup(_ value: FolderSelection) {
            group = value
            search = ""
            reconcile()
        }

        func setSearch(_ value: String) {
            search = value
            reconcile()
        }

        private func reconcile() {
            guard !busy, ready || !hasSelection else { return }
            let matches = visibleNotes
            if hasSelection && matches.contains(where: { $0.id == library.selected }) { return }
            if let next = matches.first { transition(to: next, focusEditor: false) }
            else if hasSelection { transition(to: nil, close: true) }
        }

        func select(_ id: UUID, focusEditor: Bool = true) {
            guard activeNote?.id != id, let note = library.notes.first(where: { $0.id == id }) else { return }
            transition(to: note, focusEditor: focusEditor)
        }

        func create(language: CodeLanguage?) {
            guard canCreate else { return }
            let folderID: UUID? = if case .folder(let id) = group { id } else { nil }
            search = ""
            save(opening: Note(folderID: folderID, language: language))
        }

        func addFolder(named name: String) {
            let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return }
            let folder = NoteFolder(id: UUID(), name: name)
            var next = library
            next.folders.append(folder)
            if persist(next) { setGroup(.folder(folder.id)) }
        }

        func renameFolder(_ id: UUID, to name: String) {
            let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !busy, !name.isEmpty, let index = library.folders.firstIndex(where: { $0.id == id }) else { return }
            var next = library
            next.folders[index].name = name
            persist(next)
        }

        func deleteFolder(_ id: UUID) {
            guard !busy, library.folders.contains(where: { $0.id == id }) else { return }
            var next = library
            next.folders.removeAll { $0.id == id }
            for index in next.notes.indices where next.notes[index].folderID == id {
                next.notes[index].folderID = nil
            }
            guard persist(next) else { return }
            if group == .folder(id) { setGroup(.notes) }
        }

        func move(_ id: UUID? = nil, to folder: UUID?) { editNote(id) { $0.folderID = folder } }

        func toggleTrash(_ id: UUID? = nil) { editNote(id) { $0.deletedAt = $0.deletedAt == nil ? Date() : nil } }

        func duplicate(_ id: UUID) {
            guard !busy, let source = library.notes.first(where: { $0.id == id }), source.deletedAt == nil else { return }
            busy = true
            Task {
                defer { busy = false }
                do {
                    if activeNote?.id == id && ready {
                        let snapshot = try await editor.request(Editor_Contract.save, .init())
                        _ = update(snapshot, in: id)
                    }
                    guard let current = library.notes.first(where: { $0.id == id }) else { return }
                    var next = library
                    next.notes.insert(current.duplicate(), at: 0)
                    _ = persist(next)
                } catch { failure = error.localizedDescription }
            }
        }

        func setLanguage(_ language: CodeLanguage) {
            guard let note = activeNote, let current = note.language, current != language,
                  note.deletedAt == nil, !busy, ready else { return }
            if language == .canvas || current == .canvas {
                transition(to: note, format: language)
                return
            }
            if editNote(note.id, { $0.language = language }) { send(.init(action: "language", value: language.rawValue)) }
        }

        func canvasMenu(sticky: Bool) throws -> NSHSession<Editor_Contract> {
            try bundle.makeSession(arguments: .init(kind: sticky ? "stickyMenu" : "shapeMenu"))
        }

        func canvasCommand(_ action: String, value: String) {
            guard ready, !busy, let note = activeNote, note.language == .canvas, note.deletedAt == nil else { return }
            send(.init(action: action, value: value))
        }

        func customizeToolbar() {
            guard let window = menuAnchor?.window ?? NSApp.mainWindow,
                  let toolbar = window.toolbar else { return }
            toolbar.allowsUserCustomization = true
            toolbar.autosavesConfiguration = true
            window.runToolbarCustomizationPalette(nil)
        }

        func setMarkdownVisible(_ visible: Bool) {
            guard ready, activeNote?.type == .note else { return }
            do {
                try editor.send(Editor_Contract.markdownVisible, .init(visible: visible))
                markdownVisible = visible
            } catch { failure = error.localizedDescription }
        }

        func execute(_ action: CodeAction) {
            guard !executing, !busy, ready, let note = activeNote,
                  note.type == .code, note.deletedAt == nil, let language = note.language else { return }
            let session = editor
            executing = true
            if !consoleVisible { toggleConsole() }
            Task {
                defer { executing = false }
                do {
                    let source = try await session.request(Editor_Contract.save, .init()).document
                    guard editor === session, activeNote?.language == language else { return }
                    try session.send(Editor_Contract.output, .init(message: action == .run ? "Running…" : "Testing…"))
                    let output = try await CodeRunner.execute(action, language: language, source: source)
                    guard editor === session, activeNote?.language == language else { return }
                    try session.send(Editor_Contract.output, .init(message: output))
                } catch {
                    if editor === session { failure = error.localizedDescription }
                }
            }
        }

        func toggleConsole() {
            guard ready, !busy, let language = activeNote?.language, language != .canvas else { return }
            do {
                let visible = !consoleVisible
                try editor.send(Editor_Contract.format, .init(action: "console", value: visible ? "show" : "hide"))
                consoleVisible = visible
            } catch { failure = error.localizedDescription }
        }

        @discardableResult
        private func editNote(_ id: UUID?, _ edit: (inout Note) -> Void) -> Bool {
            guard !busy, let target = id ?? activeNote?.id, let index = library.notes.firstIndex(where: { $0.id == target }) else { return false }
            var next = library
            edit(&next.notes[index])
            guard persist(next) else { return false }
            reconcile()
            return true
        }

        @discardableResult
        private func persist(_ next: NotesLibrary) -> Bool {
            do { try writeLibrary(next); library = next; return true }
            catch { failure = error.localizedDescription; return false }
        }

        func save(opening next: Note? = nil) { transition(to: next) }

        func exportNote() {
            guard ready, !busy, let note = activeNote, let window = menuAnchor?.window else { return }
            let session = editor
            Task {
                do {
                    let contents: String
                    let ext: String
                    if note.type == .note {
                        contents = try await session.request(Editor_Contract.markdown, .init()).markdown
                        ext = "md"
                    } else {
                        contents = try await session.request(Editor_Contract.save, .init()).document
                        switch note.language {
                        case .rust: ext = "rs"
                        case .python: ext = "py"
                        case .javascript: ext = "js"
                        case .swift: ext = "swift"
                        default: ext = "json"
                        }
                    }
                    let panel = NSSavePanel()
                    panel.allowedContentTypes = [UTType(filenameExtension: ext) ?? .data]
                    let name = note.title.replacingOccurrences(of: "/", with: "-")
                    panel.nameFieldStringValue = name + "." + ext
                    guard await panel.beginSheetModal(for: window) == .OK, let url = panel.url else { return }
                    try contents.write(to: url, atomically: true, encoding: .utf8)
                } catch { failure = error.localizedDescription }
            }
        }

        // Flush the outgoing pane before swapping notes or showing an empty folder.
        private func transition(to next: Note?, close: Bool = false, focusEditor: Bool = true, format: CodeLanguage? = nil) {
            guard !busy, ready || !hasSelection else { return }
            busy = true
            Task {
                defer {
                    busy = false
                    if failure == nil { reconcile() }
                }
                do {
                    if hasSelection {
                        let snapshot = try await editor.request(Editor_Contract.save, .init())
                        _ = update(snapshot, in: library.selected)
                    }
                    var updated = library
                    if let next {
                        var note = updated.notes.first { $0.id == next.id } ?? next
                        if let format, let index = updated.notes.firstIndex(where: { $0.id == note.id }) {
                            let previous = note.content
                            note.content = note.alternateContent
                            note.alternateContent = previous
                            note.language = format
                            updated.notes[index] = note
                        }
                        if !updated.notes.contains(where: { $0.id == note.id }) { updated.notes.insert(note, at: 0) }
                        updated.selected = note.id
                        var arguments = note.arguments
                        arguments.autoFocus = focusEditor && search.isEmpty
                        arguments.consoleVisible = consoleVisible
                        arguments.markdownVisible = markdownVisible
                        let session = try bundle.makeSession(arguments: arguments)
                        try writeLibrary(updated)
                        history = .init()
                        canvasSelection = .init()
                        codePaneHeight = 0
                        selection = nil
                        components = []
                        ready = false
                        hasSelection = true
                        editor = session
                        library = updated
                        if !group.includes(note), group == .code || group == .canvases {
                            group = note.language == .canvas ? .canvases : (note.language == nil ? .notes : .code)
                        }
                    } else {
                        try writeLibrary(updated)
                        if close { hasSelection = false; ready = false; components = []; selection = nil }
                    }
                    failure = nil
                } catch { failure = error.localizedDescription }
            }
        }

        func openLink(_ href: String) {
            guard let url = URL(string: href), let scheme = url.scheme?.lowercased(),
                  ((["http", "https"].contains(scheme) && url.host?.isEmpty == false) || scheme == "mailto") else {
                failure = "This link needs a web or email address."
                return
            }
            if !NSWorkspace.shared.open(url) { failure = "The link could not be opened." }
        }

        func allows(_ action: String) -> Bool { selection?.available.contains(action) == true }
        func allowsHistory(_ action: Format) -> Bool {
            guard ready, !busy, let note = activeNote, note.deletedAt == nil else { return false }
            if note.language == nil { return allows(action.rawValue) }
            return action == .undo ? history.undo : history.redo
        }

        func format(_ action: Format) { send(.init(action: action.rawValue)) }
        func color(_ color: TextColor?) { send(.init(action: "color", value: color?.rawValue ?? "default")) }

        private func send(_ edit: Editor_Contract.Edit) {
            do { try editor.send(Editor_Contract.format, edit) }
            catch { failure = error.localizedDescription }
        }

        /// Opens the formatting menu where the module reported a secondary click, as a native context menu.
        func showContextMenu(at point: Editor_Contract.ContextClick) {
            guard let menuAnchor else { return }
            selection = point.selection
            let location = NSPoint(x: point.x, y: point.y)
            if #available(macOS 14.4, *) {
                let menu = NSHostingMenu(rootView: FormatMenu(model: self))
                menu.popUp(positioning: nil, at: location, in: menuAnchor)
                return
            }
            let menu = NSMenu(title: label("format"))
            menu.autoenablesItems = false
            let item = { (title: String, edit: Editor_Contract.Edit, on: Bool) -> NSMenuItem in
                let item = NSMenuItem(title: title, action: #selector(MenuTarget.pick(_:)), keyEquivalent: "")
                let symbol = Format(rawValue: edit.action)?.symbol ?? (edit.value == "default" ? "circle" : "circle.fill")
                item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
                if let color = edit.value.flatMap(TextColor.init(rawValue:)) {
                    item.image = color.menuIcon
                }
                item.target = self.menuTarget
                item.representedObject = edit
                item.isEnabled = point.selection.available.contains(edit.action)
                item.state = on ? .on : .off
                return item
            }
            for format in Format.marks { menu.addItem(item(label(format.rawValue), .init(action: format.rawValue), format.isActive(in: selection))) }
            menu.addItem(.separator())
            for format in Format.blocks { menu.addItem(item(label(format.rawValue), .init(action: format.rawValue), format.isActive(in: selection))) }
            menu.addItem(.separator())
            menu.addItem(item(label(Format.link.rawValue), .init(action: Format.link.rawValue), Format.link.isActive(in: selection)))
            let colors = NSMenu(title: label("color"))
            for color in TextColor.allCases { colors.addItem(item(label(color.rawValue), .init(action: "color", value: color.rawValue), selection?.color == color.rawValue)) }
            colors.addItem(.separator())
            colors.addItem(item(label("default"), .init(action: "color", value: "default"), selection?.color == nil))
            let colorItem = NSMenuItem(title: label("color"), action: nil, keyEquivalent: "")
            colorItem.image = NSImage(systemSymbolName: "paintpalette", accessibilityDescription: nil)
            colorItem.submenu = colors
            colorItem.isEnabled = point.selection.available.contains("color")
            menu.addItem(colorItem)
            menu.addItem(.separator())
            for format in Format.history { menu.addItem(item(label(format.rawValue), .init(action: format.rawValue), false)) }
            menu.popUp(positioning: nil, at: location, in: menuAnchor)
        }
    }
}
