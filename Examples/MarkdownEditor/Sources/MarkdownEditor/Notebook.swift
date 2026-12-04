import SwiftUI

/// The toolbar that floats by the editor's selected text, in place of the module's own.
struct SelectionBar: View {
    let model: EditorView.ViewModel
    let selection: Editor_Contract.Selection
    let tint: Color
    var body: some View {
        HStack(spacing: 2) {
            ForEach(Format.marks) { button($0) }
            rule
            ForEach(Format.blocks) { button($0) }
            rule
            button(.link)
            Menu {
                Picker(label("color"), selection: color) {
                    ForEach(TextColor.allCases) { color in
                        Label(label(color.rawValue), systemImage: "circle.fill").tint(color.swatch).tag(TextColor?.some(color))
                    }
                    Divider()
                    Label(label("default"), systemImage: "circle").tag(TextColor?.none)
                }
                .pickerStyle(.palette)
                .labelStyle(.titleAndIcon)
            } label: {
                Image(systemName: "paintpalette").frame(width: 28, height: 28)
            }
            .menuStyle(.borderlessButton).menuIndicator(.visible).fixedSize()
            .accessibilityLabel(label("color")).help(label("color"))
            .disabled(!model.allows("color"))
        }
        .padding(3)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.separator))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label("format"))
        .contextMenu { FormatMenu(model: model) }
    }
    private var rule: some View { Divider().frame(height: 16).padding(.horizontal, 3) }
    /// The palette's selection: the color active at the selected text, with picks sent to the editor as `color` edits.
    private var color: Binding<TextColor?> {
        .init(get: { selection.color.flatMap(TextColor.init(rawValue:)) }, set: { model.color($0) })
    }
    private func button(_ format: Format) -> some View {
        let active = format.isActive(in: selection)
        return Button { model.format(format) } label: {
            Image(systemName: format.symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(active ? tint : .primary)
                .frame(width: 28, height: 28)
                .background(active ? tint.opacity(0.18) : .clear, in: Circle())
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .buttonBorderShape(.circle)
        .disabled(!model.allows(format.rawValue))
        .accessibilityLabel(label(format.rawValue)).help(label(format.rawValue))
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// Measures the native controls and positions them in the editor's top-leading coordinate space.
struct SelectionBarLayout: Layout {
    let rect: Editor_Contract.Rect?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let bar = subviews.first else { return }
        let size = bar.sizeThatFits(.unspecified)
        let margin = 8.0
        let center = rect.map { $0.x + $0.width / 2 } ?? bounds.midX - bounds.minX
        let x = min(max(margin, center - size.width / 2), max(margin, bounds.width - size.width - margin))
        let above = (rect?.y ?? 0) - size.height - margin
        let below = (rect.map { $0.y + $0.height } ?? 0) + margin
        let y = min(above >= margin ? above : max(margin, below), max(margin, bounds.height - size.height - margin))
        bar.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + y), anchor: .topLeading, proposal: .unspecified)
    }
}
