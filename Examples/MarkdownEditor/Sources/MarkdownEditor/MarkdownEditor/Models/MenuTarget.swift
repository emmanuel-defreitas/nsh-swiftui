//
//  MenuTarget.swift
//  MarkdownEditor
//
//  Created by Emmanuel De Freitas on 11/27/26.
//
import Foundation
import AppKit

extension EditorView {
    /// Forwards the edit carried by a native context menu item.
    @MainActor
    final class MenuTarget: NSObject {
        private let perform: (Editor_Contract.Edit) -> Void
        init(perform: @escaping (Editor_Contract.Edit) -> Void) { self.perform = perform }
        @objc func pick(_ sender: NSMenuItem) {
            guard let edit = sender.representedObject as? Editor_Contract.Edit else { return }
            perform(edit)
        }
    }
}
