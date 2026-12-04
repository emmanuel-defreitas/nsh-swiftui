import Foundation

enum CodeLanguage: String, CaseIterable, Codable {
    case rust, swift, python, javascript, json, canvas
    var title: String {
        switch self {
        case .javascript: "JavaScript"
        case .json: "JSON"
        default: rawValue.capitalized
        }
    }
}

struct NoteFolder: Codable, Identifiable {
    let id: UUID
    var name: String
}

enum FolderSelection: Hashable {
    case all, notes, code, canvases, trash
    case folder(UUID)

    func includes(_ note: Note) -> Bool {
        if self == .trash { return note.deletedAt != nil }
        guard note.deletedAt == nil else { return false }
        switch self {
        case .all: return true
        case .notes: return note.folderID == nil
        case .code: return note.language != nil && note.language != .canvas
        case .canvases: return note.language == .canvas
        case .folder(let id): return note.folderID == id
        case .trash: return false
        }
    }
}

enum NoteType: String, CaseIterable, Codable {
    case note, code, canvas
}

struct Note: Codable, Identifiable {
    private(set) var id: UUID
    var modified: Date
    var content: Editor_Contract.Snapshot?
    var alternateContent: Editor_Contract.Snapshot?
    var folderID: UUID?
    var language: CodeLanguage?
    var deletedAt: Date?

    var type: NoteType {
        switch language {
        case nil: .note
        case .canvas: .canvas
        default: .code
        }
    }

    init(folderID: UUID? = nil, language: CodeLanguage? = nil) {
        id = UUID()
        modified = Date()
        self.folderID = folderID
        self.language = language
    }

    func duplicate() -> Self {
        var copy = self
        copy.id = UUID()
        copy.modified = Date()
        return copy
    }

    var title: String {
        guard let title = content?.title, !title.isEmpty else { return language == .canvas ? "Canvas" : (language == nil ? "New Note" : "New Code Note") }
        return title
    }

    var plainText: String {
        guard let content else { return "" }
        if language == .canvas { return content.preview }
        if language != nil { return content.document }
        struct Node: Decodable {
            let type: String
            var text: String?
            var content: [Node]?
            var plain: String {
                if let text { return text }
                if type == "hardBreak" { return "\n" }
                let inline = ["paragraph", "heading", "codeBlock"].contains(type)
                return (content ?? []).map(\.plain).joined(separator: inline ? "" : "\n")
            }
        }
        return (try? JSONDecoder().decode(Node.self, from: Data(content.document.utf8)))?.plain ?? content.title
    }

    var arguments: Editor_Contract.Arguments {
        .init(document: content?.document, cursor: content?.cursor, kind: type == .note ? "rich" : type.rawValue,
              language: language?.rawValue, readOnly: deletedAt != nil, imagePreviews: type == .note ? ImagePreview.legacyPreviews(in: content?.document) : nil)
    }
}

struct NotesLibrary: Codable {
    var notes: [Note]
    var selected: UUID
    var folders: [NoteFolder]
    private var sampleRevision = 0

    private enum CodingKeys: String, CodingKey { case notes, selected, folders, sampleRevision }
    private enum PreviousSampleKeys: String, CodingKey { case installedSamples, installedCanvasExample }

    init(notes: [Note], selected: UUID, folders: [NoteFolder] = []) {
        self.notes = notes
        self.selected = selected
        self.folders = folders
    }

    init(from decoder: Decoder) throws {
        let data = try decoder.container(keyedBy: CodingKeys.self)
        notes = try data.decode([Note].self, forKey: .notes)
        selected = try data.decode(UUID.self, forKey: .selected)
        if let revision = try data.decodeIfPresent(Int.self, forKey: .sampleRevision) {
            sampleRevision = revision
        } else {
            let old = try decoder.container(keyedBy: PreviousSampleKeys.self)
            let canvas = try old.decodeIfPresent(Bool.self, forKey: .installedCanvasExample) ?? false
            let orchard = try old.decodeIfPresent(Bool.self, forKey: .installedSamples) ?? false
            sampleRevision = canvas ? 2 : (orchard ? 1 : 0)
        }
        folders = try data.decodeIfPresent([NoteFolder].self, forKey: .folders) ?? []
    }

    func name(of folder: UUID?) -> String {
        folders.first { $0.id == folder }?.name ?? "Notes"
    }

    static var fileURL: URL {
        let manager = FileManager.default
        let directory = ProcessInfo.processInfo.environment["NSH_NOTES_DIRECTORY"].map {
            URL(fileURLWithPath: $0, isDirectory: true)
        } ?? manager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("dev.nshui.examples.GalleryNotebook", isDirectory: true)
        return directory.appendingPathComponent("Notes.json")
    }

    static func open(at file: URL) throws -> Self {
        var library: Self
        do {
            library = try JSONDecoder().decode(Self.self, from: Data(contentsOf: file))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            library = Self(notes: [], selected: UUID())
        }
        if library.sampleRevision < 3 {
            let folder = library.folders.first { $0.name == "Examples" } ?? NoteFolder(id: UUID(), name: "Examples")
            var samples: [Note] = []
            if library.sampleRevision < 1 {
                samples.append(try sample("field-guide", "json", nil, "The pocket orchard",
                                          "Field notes from a courtyard orchard.", in: folder.id))
                samples.append(try sample("harvest", "js", .javascript, "// The pocket orchard harvest ledger",
                                          "Turn a season of picking records into a market report.", in: folder.id))
            }
            samples.append(try sample("nsh-canvas", "json", .canvas, "NSH Canvas Guide",
                                      "Colors, typography, and NSH components.", in: folder.id))
            samples.append(try sample("architecture", "json", nil, "Architecture",
                                      "How an NSH app runs, from a signal to native views.", in: folder.id))
            if library.notes.isEmpty, let first = samples.first { library.selected = first.id }
            if !library.folders.contains(where: { $0.id == folder.id }) { library.folders.append(folder) }
            library.notes.append(contentsOf: samples)
            library.sampleRevision = 3
            try library.write(to: file)
        }
        return library
    }

    private static func sample(_ name: String, _ ext: String, _ language: CodeLanguage?,
                               _ title: String, _ preview: String, in folder: UUID) throws -> Note {
        guard let url = Bundle.notesResources.url(forResource: name, withExtension: ext, subdirectory: "Samples") else {
            throw CocoaError(.fileNoSuchFile)
        }
        var note = Note(folderID: folder, language: language)
        let cursor = language == nil ? #"{"type":"text","anchor":1,"head":1}"# : ""
        note.content = .init(document: try String(contentsOf: url, encoding: .utf8), cursor: cursor, title: title, preview: preview)
        return note
    }

    func write(to file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: file, options: .atomic)
    }
}
