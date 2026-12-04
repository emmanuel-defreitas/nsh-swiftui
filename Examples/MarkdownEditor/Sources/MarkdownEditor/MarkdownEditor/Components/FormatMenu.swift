//
//  FormatMenu.swift
//  MarkdownEditor
//
//  Created by Emmanuel De Freitas on 11/27/26.
//
import SwiftUI

struct FormatMenu: View {
    let model: EditorView.ViewModel

    var body: some View {
        Group {
            ForEach(Format.marks) { row($0) }
            Divider()
            ForEach(Format.blocks) { row($0) }
            Divider()
            row(.link)
            Menu {
                ForEach(TextColor.allCases) { color in
                    Toggle(isOn: .init(get: { model.selection?.color == color.rawValue }, set: { _ in model.color(color) })) {
                        Label {
                            Text(label(color.rawValue))
                        } icon: {
                            if let image = color.menuIcon { Image(nsImage: image) }
                        }
                    }.labelStyle(.titleAndIcon)
                }
                Divider()
                Toggle(isOn: .init(get: { model.selection?.color == nil }, set: { _ in model.color(nil) })) { Label(label("default"), systemImage: "circle") }
                    .labelStyle(.titleAndIcon)
            } label: { Label(label("color"), systemImage: "paintpalette") }
            .disabled(!model.allows("color"))
            Divider()
            ForEach(Format.history) { format in
                Button { model.format(format) } label: { Label(label(format.rawValue), systemImage: format.symbol) }
                    .disabled(!model.allows(format.rawValue))
            }
        }.labelStyle(.titleAndIcon)
    }
    private func row(_ format: Format) -> some View {
        Toggle(isOn: .init(get: { format.isActive(in: model.selection) }, set: { _ in model.format(format) })) {
            Label(label(format.rawValue), systemImage: format.symbol)
        }.disabled(!model.allows(format.rawValue))
    }
}
