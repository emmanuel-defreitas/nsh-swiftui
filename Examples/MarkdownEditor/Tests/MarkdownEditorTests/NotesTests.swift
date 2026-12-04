import AppKit
import SwiftUI
import XCTest
@testable import MarkdownEditor

final class NotesTests: XCTestCase {
    func testOpeningAnUnreadableLibraryPreservesItsBytes() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let original = Data("incomplete archive".utf8)
        try original.write(to: file)
        XCTAssertThrowsError(try NotesLibrary.open(at: file))
        XCTAssertEqual(try Data(contentsOf: file), original)
    }

    @MainActor
    func testEveryFileFormatHasMenuArtwork() throws {
        for format in CodeLanguage.allCases {
            let icon = try XCTUnwrap(Bundle.notesResources.image(forResource: "file-" + format.rawValue), format.title)
            XCTAssertTrue(icon.isTemplate, "\(format.title) must follow the highlighted menu foreground")
            XCTAssertGreaterThan(icon.size.width, 0)
            XCTAssertGreaterThan(icon.size.height, 0)
        }
    }

    func testLegacyNoteOpensInDefaultFolder() throws {
        let id = UUID()
        let bytes = Data(#"{"selected":"\#(id)","notes":[{"id":"\#(id)","modified":0}]}"#.utf8)
        let library = try JSONDecoder().decode(NotesLibrary.self, from: bytes)
        let note = try XCTUnwrap(library.notes.first)
        XCTAssertEqual(library.selected, id)
        XCTAssertTrue(library.folders.isEmpty)
        XCTAssertTrue(FolderSelection.notes.includes(note))
        XCTAssertNil(note.language)
        XCTAssertEqual(note.type, .note)
        XCTAssertEqual(note.arguments.kind, "rich")
    }

    func testLegacyCodeAndCanvasNotesUseTheirSavedLanguage() throws {
        for (language, expected) in [(CodeLanguage.javascript, NoteType.code), (.canvas, .canvas)] {
            let bytes = Data(#"{"id":"\#(UUID())","modified":0,"language":"\#(language.rawValue)"}"#.utf8)
            let note = try JSONDecoder().decode(Note.self, from: bytes)
            XCTAssertEqual(note.type, expected)
            XCTAssertEqual(note.arguments.kind, expected.rawValue)
        }
    }

    @MainActor
    func testCodeNoteSearchMoveTrashAndReopen() async throws {
        guard ProcessInfo.processInfo.environment["NSHUI_TEST_NATIVE"] == "1" else {
            throw XCTSkip("Set NSHUI_TEST_NATIVE=1 to mount the bundled runtime.")
        }
        _ = NSApplication.shared
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("Notes.json")
        let folder = NoteFolder(id: UUID(), name: "Work")
        var code = Note(language: .rust)
        let source = "fn main() {\n    // Find this line\n}"
        code.content = .init(document: source, cursor: "[[1,4,1,4]]", title: "fn main() {", preview: "// Find this line")
        try NotesLibrary(notes: [code], selected: code.id, folders: [folder]).write(to: file)

        let model = try EditorView.ViewModel(file: file)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 700, height: 480),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = NSHostingView(rootView: EditorView(model: model))
        window.makeKeyAndOrderFront(nil)
        try await waitUntil { model.ready && window.firstResponder is NSTextView }
        let restored = try await model.editor.request(Editor_Contract.save, .init())
        XCTAssertEqual(restored.document, source)
        XCTAssertEqual(restored.cursor, code.content?.cursor)
        XCTAssertFalse(model.allowsHistory(.undo))
        let input = try XCTUnwrap(window.firstResponder as? NSTextView)
        input.insertText("changed", replacementRange: NSRange(location: NSNotFound, length: 0))
        try await waitUntil { model.allowsHistory(.undo) }
        let edited = try await model.editor.request(Editor_Contract.save, .init())
        XCTAssertNotEqual(edited.document, source)
        model.format(.undo)
        try await waitUntil { model.allowsHistory(.redo) && model.activeNote?.content?.document == source }
        model.format(.redo)
        try await waitUntil { model.activeNote?.content?.document == edited.document }
        model.format(.undo)
        try await waitUntil { model.activeNote?.content?.document == source }
        model.setLanguage(.swift)
        model.move(to: folder.id)
        model.setGroup(.folder(folder.id))
        model.setSearch("find THIS")
        XCTAssertEqual(model.visibleNotes.map(\.id), [code.id])
        model.renameFolder(folder.id, to: "  Research  ")
        XCTAssertEqual(model.groupName, "Research")
        XCTAssertEqual(try NotesLibrary.open(at: file).name(of: folder.id), "Research")
        model.toggleTrash()
        try await waitUntil { !model.busy && !model.hasSelection }
        XCTAssertTrue(model.visibleNotes.isEmpty)
        model.setGroup(.trash)
        try await waitUntil { model.ready && !model.busy }
        XCTAssertEqual(model.activeNote?.arguments.readOnly, true)
        model.toggleTrash()
        try await waitUntil { !model.busy && !model.hasSelection }

        let saved = try NotesLibrary.open(at: file)
        let note = try XCTUnwrap(saved.notes.first)
        XCTAssertEqual(note.content?.document, source)
        XCTAssertEqual(note.language, .swift)
        XCTAssertEqual(note.folderID, folder.id)
        XCTAssertNil(note.deletedAt)
        model.setGroup(.folder(folder.id))
        try await waitUntil { model.ready && !model.busy }
        model.deleteFolder(folder.id)
        XCTAssertEqual(model.group, .notes)
        let afterDeletion = try NotesLibrary.open(at: file)
        XCTAssertFalse(afterDeletion.folders.contains { $0.id == folder.id })
        let moved = try XCTUnwrap(afterDeletion.notes.first { $0.id == code.id })
        XCTAssertNil(moved.folderID)
        XCTAssertEqual(moved.content?.document, source)

    }

    @MainActor
    func testCanvasAndCodeKeepIndependentDocumentsAcrossReopen() async throws {
        guard ProcessInfo.processInfo.environment["NSHUI_TEST_NATIVE"] == "1" else {
            throw XCTSkip("Set NSHUI_TEST_NATIVE=1 to mount the bundled runtime.")
        }
        _ = NSApplication.shared
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("Notes.json")
        var note = Note(language: .canvas)
        let line = "[[[1.0,2.0],[3.0,4.0]]]"
        note.content = .init(document: line, cursor: "", title: "Canvas", preview: "1 stroke")
        note.alternateContent = .init(document: "fn main() {}", cursor: "[[0,0,0,0]]", title: "fn main() {}", preview: "")
        try NotesLibrary(notes: [note], selected: note.id).write(to: file)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 700, height: 480),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let model = try EditorView.ViewModel(file: file)
        window.contentView = NSHostingView(rootView: EditorView(model: model))
        window.makeKeyAndOrderFront(nil)
        try await waitUntil { model.ready && model.codePaneHeight > 100 }
        model.setLanguage(.rust)
        try await waitUntil { model.ready && !model.busy && model.activeNote?.language == .rust }
        let code = try await model.editor.request(Editor_Contract.save, .init())
        XCTAssertEqual(code.document, "fn main() {}")
        let height = model.codePaneHeight
        model.toggleConsole()
        try await waitUntil { model.codePaneHeight > height + 60 }
        model.toggleConsole()
        try await waitUntil { abs(model.codePaneHeight - height) < 2 }
        model.setLanguage(.canvas)
        try await waitUntil { model.ready && !model.busy && model.activeNote?.language == .canvas }
        window.contentView = nil

        let reopened = try EditorView.ViewModel(file: file)
        window.contentView = NSHostingView(rootView: EditorView(model: reopened))
        try await waitUntil { reopened.ready }
        let canvas = try await reopened.editor.request(Editor_Contract.save, .init())
        let points = try JSONDecoder().decode([[[Double]]].self, from: Data(canvas.document.utf8))
        XCTAssertEqual(points, [[[1, 2], [3, 4]]])
        XCTAssertEqual(reopened.activeNote?.alternateContent?.document, code.document)
    }

    func testSampleDocumentsAreInstalledOnceAndRespectExistingSelection() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("Notes.json")
        let existing = Note()
        try NotesLibrary(notes: [existing], selected: existing.id).write(to: file)
        var library = try NotesLibrary.open(at: file)
        XCTAssertEqual(library.selected, existing.id)
        let folder = try XCTUnwrap(library.folders.first { $0.name == "Examples" })
        let samples = library.notes.filter { $0.folderID == folder.id }
        XCTAssertEqual(samples.count, 4)
        XCTAssertGreaterThan(try XCTUnwrap(samples.first { $0.language == nil }).plainText.count, 2800)
        XCTAssertGreaterThan(try XCTUnwrap(samples.first { $0.language == .javascript }).plainText.components(separatedBy: "\n").count, 60)
        let drawing = try XCTUnwrap(samples.first { $0.language == .canvas })
        XCTAssertEqual(drawing.title, "NSH Canvas Guide")
        let article = try XCTUnwrap(samples.first { $0.title == "Architecture" })
        XCTAssertTrue(article.plainText.contains("The engine thread"))
        XCTAssertTrue(article.plainText.contains("The crates"))
        library.notes.removeAll { $0.id == drawing.id }
        try library.write(to: file)
        XCTAssertEqual(try NotesLibrary.open(at: file).notes.map(\.id), library.notes.map(\.id))
    }

    func testExistingLibraryGetsCanvasExampleOnce() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let edited = Note(language: .canvas)
        let old = NotesLibrary(notes: [edited], selected: edited.id)
        var archive = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
        archive["installedSamples"] = true
        archive.removeValue(forKey: "sampleRevision")
        archive["installedCanvasExample"] = true
        try JSONSerialization.data(withJSONObject: archive).write(to: file)
        let upgraded = try NotesLibrary.open(at: file)
        XCTAssertEqual(upgraded.selected, edited.id)
        XCTAssertEqual(upgraded.notes.map(\.id).first, edited.id)
        XCTAssertEqual(upgraded.notes.map(\.title), [edited.title, "NSH Canvas Guide", "Architecture"])
        XCTAssertEqual(try NotesLibrary.open(at: file).notes.map(\.id), upgraded.notes.map(\.id))
    }

    func testRunAndTestCaptureIndependentResults() async throws {
        let run = try await CodeRunner.execute(.run, language: .python, source: "print(6 * 7)")
        XCTAssertTrue(run.contains("exit 0\n42"))
        let test = try await CodeRunner.execute(.test, language: .python, source: """
            import unittest
            class Sample(unittest.TestCase):
                def test_value(self):
                    self.assertEqual(2, 3)
            """)
        XCTAssertTrue(test.contains("exit 1"))
        XCTAssertTrue(test.contains("AssertionError"))
    }

    @MainActor
    func testCanvasToolbarEditsAndCreationFromCanvasShelf() async throws {
        guard ProcessInfo.processInfo.environment["NSHUI_TEST_NATIVE"] == "1" else {
            throw XCTSkip("Set NSHUI_TEST_NATIVE=1 to mount the bundled runtime.")
        }
        _ = NSApplication.shared
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("Notes.json")
        let model = try EditorView.ViewModel(file: file)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 700, height: 480),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = NSHostingView(rootView: EditorView(model: model))
        window.makeKeyAndOrderFront(nil)
        try await waitUntil { model.ready }
        model.setGroup(.canvases)
        try await waitUntil { model.ready && model.activeNote?.language == .canvas }
        let boardID = model.library.selected
        func objects() async throws -> [[String: Any]] {
            let value = try await model.editor.request(Editor_Contract.save, .init())
            let array = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(value.document.utf8)) as? [Any])
            return array.compactMap { $0 as? [String: Any] }
        }
        let original = try await objects()
        XCTAssertTrue(original.contains { $0["kind"] as? String == "nshlogo" })
        XCTAssertTrue(original.contains { ($0["text"] as? String)?.contains("NSH Canvas component in Rust") == true })
        for shape in ["square", "circle", "rectangle", "star", "hexagon"] {
            model.canvasCommand("shape", value: shape)
            let inserted = try await objects()
            XCTAssertEqual(inserted.last?["kind"] as? String, shape)
            try await waitUntil { model.canvasSelection.kind == .shape }
            model.canvasCommand("remove", value: "")
            try await waitUntil { model.canvasSelection.kind == nil }
        }
        for (color, fill) in [("Green", 0xb6dfaa), ("Blue", 0xa9d9f4), ("Pink", 0xf5b6d0), ("Yellow", 0xffe696)] {
            model.canvasCommand("stickyColor", value: color)
            let inserted = try await objects()
            XCTAssertEqual(inserted.last?["text"] as? String, "")
            XCTAssertEqual(inserted.last?["fill"] as? Int, fill)
            try await waitUntil { model.canvasSelection.kind == .sticky }
            model.canvasCommand("remove", value: "")
            try await waitUntil { model.canvasSelection.kind == nil }
        }
        model.canvasCommand("shape", value: "diamond")
        model.canvasCommand("border", value: "thick")
        model.canvasCommand("fill", value: "ed7645")
        let shapes = try await objects()
        XCTAssertEqual(shapes.last?["kind"] as? String, "diamond")
        XCTAssertEqual(shapes.last?["border"] as? Int, 5)
        XCTAssertEqual(shapes.last?["fill"] as? Int, 0xed7645)
        try await waitUntil { model.canvasSelection.rgb == 0xed7645 }
        model.canvasCommand("sticky", value: "Rain on Monday")
        try await waitUntil { model.allowsHistory(.undo) }
        model.format(.undo)
        let undone = try await objects()
        XCTAssertEqual(undone.count, shapes.count)
        try await waitUntil { model.allowsHistory(.redo) }
        model.format(.redo)
        let redone = try await objects()
        XCTAssertEqual(redone.last?["text"] as? String, "Rain on Monday")
        model.canvasCommand("text", value: "")
        try await waitUntil { window.firstResponder is NSTextView }
        let input = try XCTUnwrap(window.firstResponder as? NSTextView)
        input.insertText("A canvas annotation", replacementRange: NSRange(location: NSNotFound, length: 0))
        try await waitUntil { model.activeNote?.content?.document.contains("A canvas annotation") == true }
        model.canvasCommand("fontSize", value: "24")
        model.canvasCommand("bold", value: "")
        try await waitUntil { model.canvasSelection.kind == .text && model.canvasSelection.fontSize == 24 && model.canvasSelection.bold == false }
        let text = try await objects()
        XCTAssertEqual(text.last?["text"] as? String, "A canvas annotation")
        XCTAssertEqual(text.last?["font_size"] as? Int, 24)
        model.duplicate(boardID)
        try await waitUntil { !model.busy }
        let copy = try XCTUnwrap(model.library.notes.first)
        XCTAssertNotEqual(copy.id, boardID)
        XCTAssertEqual(copy.content, model.activeNote?.content)
        XCTAssertEqual(copy.folderID, model.activeNote?.folderID)
        model.create(language: nil)
        try await waitUntil { model.ready && !model.busy && model.activeNote?.arguments.kind == "rich" }
        XCTAssertTrue(model.group.includes(try XCTUnwrap(model.activeNote)))
        let restored = try XCTUnwrap(try NotesLibrary.open(at: file).notes.first { $0.id == boardID })
        XCTAssertTrue(restored.content?.document.contains("Rain on Monday") == true)
    }

    @MainActor
    func testInsertSwitchAndReopen() async throws {
        guard ProcessInfo.processInfo.environment["NSHUI_TEST_NATIVE"] == "1" else {
            throw XCTSkip("Set NSHUI_TEST_NATIVE=1 with the bundled runtime built.")
        }
        _ = NSApplication.shared
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("Notes.json")
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 700, height: 480),
                              styleMask: [.titled], backing: .buffered, defer: false)
        func mount(_ model: EditorView.ViewModel) {
            window.contentView = NSHostingView(rootView: EditorView(model: model))
            window.contentView?.layoutSubtreeIfNeeded()
        }

        let model = try EditorView.ViewModel(file: file)
        mount(model)
        window.makeKeyAndOrderFront(nil)
        try await waitUntil { !model.components.isEmpty }
        let exported = try await model.editor.request(Editor_Contract.markdown, .init())
        XCTAssertTrue(exported.markdown.contains("# The pocket orchard"))
        let originalCount = model.library.notes.count
        let first = model.library.selected
        try await model.insert(try XCTUnwrap(model.components.first { $0.id == "table" }))
        let second = Note()
        model.save(opening: second)
        try await waitUntil { model.library.selected == second.id && !model.components.isEmpty }
        let image = try XCTUnwrap(model.components.first { $0.id == "image" })
        let url = directory.appendingPathComponent("Orchard.png")
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 4, pixelsHigh: 2,
                                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        try XCTUnwrap(bitmap?.representation(using: .png, properties: [:])).write(to: url)
        try await model.insert(image, imageURL: url)
        func imageView(in view: NSView) -> NSView? {
            if view.accessibilityLabel() == "Orchard" { return view }
            for child in view.subviews {
                if let match = imageView(in: child) { return match }
            }
            return nil
        }
        let root = try XCTUnwrap(window.contentView)
        try await waitUntil { (imageView(in: root)?.bounds.width ?? 0) > 100 }
        let imageView = try XCTUnwrap(imageView(in: root))
        let splitWidth = imageView.bounds.width
        XCTAssertEqual(imageView.bounds.height, splitWidth / 2, accuracy: 1)
        model.setMarkdownVisible(false)
        try await waitUntil { abs(imageView.bounds.width - (root.bounds.width - 104)) <= 1 }
        XCTAssertGreaterThan(imageView.bounds.width, splitWidth + 100)
        XCTAssertEqual(imageView.bounds.height, imageView.bounds.width / 2, accuracy: 1)
        model.setMarkdownVisible(true)
        try await waitUntil { abs(imageView.bounds.width - splitWidth) <= 1 }
        let imageSnapshot = try await model.editor.request(Editor_Contract.save, .init())
        XCTAssertTrue(imageSnapshot.document.contains("data:image/png;base64,"))
        XCTAssertNil(ImagePreview.legacyPreviews(in: imageSnapshot.document))
        try FileManager.default.removeItem(at: url)
        let withImage = try await model.editor.request(Editor_Contract.markdown, .init())
        XCTAssertTrue(withImage.markdown.contains("![Orchard]("))
        XCTAssertTrue(withImage.markdown.contains("Orchard.png"))
        try await waitUntil { model.allowsHistory(.undo) }
        model.format(.undo)
        try await waitUntil { model.allowsHistory(.redo) }
        let withoutImage = try await model.editor.request(Editor_Contract.markdown, .init())
        XCTAssertFalse(withoutImage.markdown.contains("Orchard.png"))
        model.format(.redo)
        let restoredImage = try await model.editor.request(Editor_Contract.markdown, .init())
        XCTAssertEqual(restoredImage.markdown, withImage.markdown)
        try await model.insert(try XCTUnwrap(model.components.first { $0.id == "numbered" }))
        model.select(first)
        try await waitUntil { model.library.selected == first && !model.components.isEmpty }
        let table = try await model.editor.request(Editor_Contract.save, .init())
        XCTAssertTrue(table.document.contains(#""type":"table""#))
        XCTAssertFalse(table.document.contains("orderedList"))
        window.contentView = nil

        let reopened = try EditorView.ViewModel(file: file)
        XCTAssertEqual(reopened.library.selected, first)
        XCTAssertEqual(reopened.library.notes.count, originalCount + 1)
        mount(reopened)
        try await waitUntil { !reopened.components.isEmpty }
        let restored = try await reopened.editor.request(Editor_Contract.save, .init())
        XCTAssertEqual(restored, table)
        reopened.select(second.id)
        try await waitUntil { reopened.library.selected == second.id && !reopened.components.isEmpty }
        let list = try await reopened.editor.request(Editor_Contract.save, .init())
        XCTAssertTrue(list.document.contains(#""type":"orderedList""#))
        XCTAssertFalse(list.document.contains(#""type":"table""#))
        window.contentView = nil
    }

    @MainActor
    func testKeystrokesDuringTableMenuDismissalGoIntoFirstCell() async throws {
        guard ProcessInfo.processInfo.environment["NSHUI_TEST_NATIVE"] == "1" else {
            throw XCTSkip("Set NSHUI_TEST_NATIVE=1 with the bundled runtime built.")
        }
        _ = NSApplication.shared
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("Notes.json")
        var note = Note()
        note.content = .init(document: #"{"type":"doc","content":[{"type":"paragraph","content":[{"type":"text","text":"Before"}]}]}"#,
                             cursor: #"{"type":"text","anchor":7,"head":7}"#, title: "Before", preview: "")
        try NotesLibrary(notes: [note], selected: note.id).write(to: file)

        let model = try EditorView.ViewModel(file: file)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 700, height: 480),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = NSHostingView(rootView: EditorView(model: model))
        window.makeKeyAndOrderFront(nil)
        try await waitUntil { !model.components.isEmpty && window.firstResponder is NSTextView }

        let input = try XCTUnwrap(InsertMenu.PendingInput(in: window))
        func keyDown(_ key: String, code: UInt16) throws -> NSEvent {
            try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: code))
        }
        window.sendEvent(try keyDown("a", code: 0))
        window.sendEvent(try keyDown("b", code: 11))
        try await input.holdKeys {
            try await model.insert(try XCTUnwrap(model.components.first { $0.id == "table" }))
            NSApp.sendEvent(try keyDown("c", code: 8))
        }
        input.finish()

        struct Node: Decodable {
            let type: String
            var content: [Node]?
            var text: String?
        }
        let saved = try await model.editor.request(Editor_Contract.save, .init())
        let doc = try JSONDecoder().decode(Node.self, from: Data(saved.document.utf8))
        XCTAssertEqual(doc.content?.first?.content?.first?.text, "Before")
        let table = try XCTUnwrap(doc.content?.first { $0.type == "table" })
        let firstCell = try XCTUnwrap(table.content?.first?.content?.first)
        XCTAssertEqual(firstCell.content?.first?.content?.first?.text, "abc")
    }

    @MainActor
    func testPaneAnimationFrames() async throws {
        guard ProcessInfo.processInfo.environment["NSHUI_TEST_NATIVE"] == "1",
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            throw XCTSkip("Requires native rendering with motion enabled.")
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = try EditorView.ViewModel(file: directory.appendingPathComponent("Notes.json"))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 760, height: 520),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = NSHostingView(rootView: EditorView(model: model))
        window.makeKeyAndOrderFront(nil)
        try await waitUntil { model.ready }
        func views(_ view: NSView) -> [NSView] {
            [view] + view.subviews.flatMap(views)
        }
        // Sample native frames to catch a toggle that jumps directly to its final size.
        func checkTransition(_ axis: KeyPath<CGRect, CGFloat>, opening: Bool, toggle: () -> Void,
                             line: UInt = #line) async throws {
            let root = try XCTUnwrap(window.contentView)
            var sizes = Dictionary(uniqueKeysWithValues: views(root).map {
                (ObjectIdentifier($0), [Int($0.frame[keyPath: axis].rounded())])
            })
            toggle()
            let timeout = ContinuousClock.now + .seconds(2)
            repeat {
                try await Task.sleep(for: .milliseconds(12))
                for view in views(root) {
                    let key = ObjectIdentifier(view)
                    guard let initial = sizes[key]?.first else { continue }
                    let current = Int(view.frame[keyPath: axis].rounded())
                    if current != sizes[key]?.last { sizes[key]?.append(current) }
                    let crossed = opening ? (initial == 0 && current > 60) : (initial > 60 && current == 0)
                    if crossed, (sizes[key]?.count ?? 0) >= 3 { return }
                }
            } while ContinuousClock.now < timeout
            XCTFail("Expected a pane to pass through intermediate sizes", line: line)
        }
        try await checkTransition(\.width, opening: false) { model.setMarkdownVisible(false) }
        try await checkTransition(\.width, opening: true) { model.setMarkdownVisible(true) }
        let code = try XCTUnwrap(model.library.notes.first { $0.type == .code })
        model.select(code.id)
        try await waitUntil { model.ready && model.codePaneHeight > 0 }
        try await checkTransition(\.height, opening: false) { model.toggleConsole() }
        try await checkTransition(\.height, opening: true) { model.toggleConsole() }
    }

    @MainActor
    private func waitUntil(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(6)
        while !condition() {
            guard ContinuousClock.now < deadline else { throw CocoaError(.coderValueNotFound) }
            try await Task.sleep(for: .milliseconds(20))
        }
    }
}
