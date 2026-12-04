//
//  MenuAnchor.swift
//  MarkdownEditor
//
//  Created by Emmanuel De Freitas on 11/27/26.
//
import SwiftUI

struct MenuAnchor: NSViewRepresentable {
    let model: EditorView.ViewModel
    final class FlippedView: NSView {
        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
    func makeNSView(context: Context) -> FlippedView {
        let view = FlippedView()
        model.menuAnchor = view
        return view
    }
    func updateNSView(_ view: FlippedView, context: Context) {}
}
