import Foundation
import NSHUI

enum Editor_Contract: NSHContract {
    struct Arguments: Encodable {
        var document: String?
        var cursor: String?
        var kind = "rich"
        var language: String?
        var readOnly = false
        var autoFocus = true
        var consoleVisible = true
        var markdownVisible = true
        var imagePreviews: [String: ImagePreview]?
    }
    struct FileCommand: Decodable {
        enum Action: String, Decodable { case new, newCode, save }
        let action: Action
    }
    static let fileCommand = NSHEvent<Self, FileCommand>("editor.fileCommand")
    struct Empty: Codable {}
    struct History: Decodable {
        var undo = false
        var redo = false
    }
    static let history = NSHEvent<Self, History>("editor.history")
    struct CodePane: Decodable { let height: Double }
    struct CanvasSelection: Decodable {
        enum Kind: String, Decodable { case shape, text, sticky, stroke }
        var kind: Kind?
        var rgb: Int?
        var bold: Bool?
        var fontSize: Int?
        var border: Double?
    }
    static let canvasSelection = NSHEvent<Self, CanvasSelection>("editor.canvasSelection")
    static let canvasTool = NSHEvent<Self, Edit>("editor.canvasTool")
    struct SaveStatus: Encodable { let message: String }
    static let codePane = NSHEvent<Self, CodePane>("editor.codePane")
    struct Visibility: Encodable { let visible: Bool }
    static let markdownVisible = NSHCommand<Self, Visibility>("editor.markdownVisible")
    static let output = NSHCommand<Self, SaveStatus>("editor.output")
    static let saveStatus = NSHCommand<Self, SaveStatus>("editor.saveStatus")
    struct OpenLink: Decodable { let href: String }
    static let openLink = NSHEvent<Self, OpenLink>("editor.openLink")
    struct Component: Codable, Identifiable, Sendable {
        let id, group, title: String
    }
    struct Ready: Decodable { let components: [Component] }
    struct Insert: Encodable {
        let id: String
        var imageURL: URL? = nil
        var alt: String? = nil
        var preview: ImagePreview?
    }

    static let ready = NSHEvent<Self, Ready>("editor.ready")
    static let insert = NSHRequest<Self, Insert, Empty>("editor.insert", reply: "editor.inserted")
    static let format = NSHCommand<Self, Edit>("editor.format")
    static let changed = NSHEvent<Self, Snapshot>("editor.changed")
    struct Markdown: Decodable, Sendable { let markdown: String }
    static let markdown = NSHRequest<Self, Empty, Markdown>("editor.exportMarkdown", reply: "editor.markdown")
    static let save = NSHRequest<Self, Empty, Snapshot>("editor.save", reply: "editor.snapshot")
    static let selection = NSHEvent<Self, SelectionChange>("editor.selection")
    static let contextMenu = NSHEvent<Self, ContextClick>("editor.contextmenu")
}
