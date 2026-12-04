//
//  Contract+Editor.swift
//  MarkdownEditor
//
//  Created by Emmanuel De Freitas on 11/27/26.
//

import SwiftUI

extension Editor_Contract {
    struct Edit: Codable, Sendable {
        let action: String
        var value: String? = nil
    }
    struct Snapshot: Codable, Sendable, Equatable {
        let document, cursor, title, preview: String
    }
    struct Rect: Codable, Sendable, Equatable { let x, y, width, height: Double }
        /// A range of selected text in the editor: what it says, where it is on the page, and what is active at it.
    struct Selection: Codable, Sendable, Equatable {
        let text: String
        let rect: Rect?
        let showsToolbar: Bool
        let available: Set<String>
        let marks: [String]
        let block: String?
        let color: String?
    }
    struct SelectionChange: Codable, Sendable { let selection: Selection? }
    struct ContextClick: Codable, Sendable {
        let x, y: Double
        let selection: Selection
    }
}
