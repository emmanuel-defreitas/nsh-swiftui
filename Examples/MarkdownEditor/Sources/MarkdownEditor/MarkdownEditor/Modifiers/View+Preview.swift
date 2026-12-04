//
//  View+Preview.swift
//  MarkdownEditor
//
//  Created by Emmanuel De Freitas on 11/27/26.
//

import SwiftUI

#if DEBUG
struct WindowPreview: ViewModifier {

    func body(content: Content) -> some View {
        content
            .padding()
            .frame(minWidth: 700, minHeight: 400)
            .previewDisplayName("Window")
            .previewLayout(.sizeThatFits)
            .previewDevice("macOS 11")
            .presentedWindowStyle(.hiddenTitleBar)
            .presentedWindowToolbarStyle(.unified)
    }
}

extension View {
    public func previewInWindow() -> some View {
        modifier(WindowPreview())
    }
}
#endif
