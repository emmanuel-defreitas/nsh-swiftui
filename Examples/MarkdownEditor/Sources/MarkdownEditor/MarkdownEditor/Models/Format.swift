//
//  Format.swift
//  MarkdownEditor
//
//  Created by Emmanuel De Freitas on 11/27/26.
//
import SwiftUI

    /// A formatting action of the editor. Its raw value is the `editor.format` action the module runs and its label's key.
enum Format: String, CaseIterable, Identifiable {
    case bold, italic, underline, strike, code, highlight
    case text, h1, h2, h3, bullet, todo
    case link
    case undo, redo
    var id: Self { self }
    var symbol: String {
        switch self {
            case .bold: "bold"
            case .italic: "italic"
            case .underline: "underline"
            case .strike: "strikethrough"
            case .code: "chevron.left.forwardslash.chevron.right"
            case .highlight: "highlighter"
            case .text: "text.alignleft"
            case .h1: "textformat.size.larger"
            case .h2: "textformat.size"
            case .h3: "textformat.size.smaller"
            case .bullet: "list.bullet"
            case .todo: "checklist"
            case .link: "link"
            case .undo: "arrow.uturn.backward"
            case .redo: "arrow.uturn.forward"
        }
    }
    static let textStyles: [Format] = [.h1, .h2, .h3, .text]

    var menuFont: Font {
        switch self {
        case .h1: .title.bold()
        case .h2: .title2.weight(.semibold)
        case .h3: .headline
        default: .body
        }
    }

    static let marks: [Format] = [.bold, .italic, .underline, .strike, .code, .highlight]
    static let blocks: [Format] = [.h1, .h2, .h3, .bullet, .todo]
    static let history: [Format] = [.undo, .redo]

        /// Whether the selection already has this format.
    func isActive(in selection: Editor_Contract.Selection?) -> Bool {
        guard let selection else { return false }
        switch self {
            case .link: return selection.marks.contains("link")
            case _ where Format.marks.contains(self): return selection.marks.contains(rawValue)
            case _ where Format.blocks.contains(self) || self == .text: return selection.block == rawValue
            default: return false
        }
    }
}

enum TextColor: String, CaseIterable, Identifiable {
    case gray, red, orange, green, blue, purple
    var id: Self { self }
    var menuIcon: NSImage? {
        NSImage(systemSymbolName: "circle.inset.filled", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(paletteColors: [NSColor(swatch), .labelColor]))
    }

    var swatch: Color {
        switch self {
        case .gray: .gray
        case .red: .red
        case .orange: .orange
        case .green: .green
        case .blue: .blue
        case .purple: .purple
        }
    }
}
