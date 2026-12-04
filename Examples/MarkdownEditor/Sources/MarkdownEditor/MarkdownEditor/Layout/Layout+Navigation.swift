//
//  Layout+Navigation.swift
//  MarkdownEditor
//
//  Created by Emmanuel De Freitas on 11/27/26.
//

import SwiftUI

extension LayoutSpace {
    struct NavigationSplit<Sidebar: View, Content: View, Detail: View>: View {

        private var sidebar: Sidebar
        private var content: Content
        private var detail: Detail

        public init(
            sidebar:() -> Sidebar,
            content:() -> Content,
            detail: () -> Detail
        ) {
                self.sidebar = sidebar()
                self.content = content()
                self.detail = detail()
        }

        public init(sidebar: () -> Sidebar, content: () -> Content) where Detail == EmptyView {
            self.sidebar = sidebar()
            self.content = content()
            self.detail = EmptyView()
        }

        public init(content: () -> Content) where Sidebar == EmptyView, Detail == EmptyView {
            self.sidebar = EmptyView()
            self.content = content()
            self.detail = EmptyView()
        }

        public init(content: () -> Content, detail: () -> Detail) where Sidebar == EmptyView {
            self.sidebar = EmptyView()
            self.content = content()
            self.detail = detail()
        }

        public init(sidebar: () -> Sidebar) where Content == EmptyView, Detail == EmptyView {
            self.sidebar = sidebar()
            self.content = EmptyView()
            self.detail = EmptyView()
        }

        var body: some View {
            NavigationSplitView(
                columnVisibility: .constant(.all),
                preferredCompactColumn: .constant(.detail)) {
                    sidebar
            } content: {
                content
            } detail: {
                detail
            }
        }
    }
}


#if DEBUG
#Preview {
    VStack {
        LayoutSpace.NavigationSplit {
            Text("Sidebar")
        } content: {
            Text("Content")
        } detail: {
            Text("Detail")
        }
    }
    .previewInWindow()
}
#endif
