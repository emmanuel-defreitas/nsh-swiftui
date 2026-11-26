import AppKit
import NSHUI
import SwiftUI

private enum Gallery: NSHContract {
    struct Arguments: Encodable { let page: String }
    struct Edit: Codable, Sendable { let action: String }
    struct Change: Codable, Sendable { let edited: Bool }
    struct Photo: Codable, Sendable, Identifiable {
        let title, author, image: String
        let views: Int
        var id: String { title }
    }
    static let format = NSHCommand<Gallery, Edit>("editor.format")
    static let changed = NSHEvent<Gallery, Change>("editor.changed")
    static let selected = NSHEvent<Gallery, Photo>("photo.selected")
}

private let labels: [String: String] = {
    guard let url = Bundle.module.url(forResource: "Labels", withExtension: "json"),
          let data = try? Data(contentsOf: url),
          let strings = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
    return strings
}()
private func label(_ key: String) -> String { labels[key] ?? key }

private enum Format: String, CaseIterable, Identifiable {
    case bold, heading, bullet, undo
    var id: Self { self }
    var symbol: String {
        switch self {
        case .bold: "bold"
        case .heading: "textformat.size"
        case .bullet: "list.bullet"
        case .undo: "arrow.uturn.backward"
        }
    }
}

private enum Page: String, CaseIterable, Identifiable {
    case editor, photos
    var id: Self { self }
    var symbol: String { self == .editor ? "doc.richtext" : "photo.on.rectangle" }
}

@MainActor
private final class Notebook: ObservableObject {
    let editor, photos: NSHSession<Gallery>
    @Published var page: Page? = .editor
    @Published var photo: Gallery.Photo?
    @Published var edited = false
    @Published var failure: String?

    init() throws {
        let bundle = try NSHBundle<Gallery>(resource: "GalleryModule", in: .module)
        editor = try bundle.makeSession(arguments: .init(page: "editor"))
        photos = try bundle.makeSession(arguments: .init(page: "photos"))
    }

    func format(_ action: String) {
        do { try editor.send(Gallery.format, .init(action: action)) }
        catch { failure = error.localizedDescription }
    }
}

private struct NotebookWindow: View {
    @ObservedObject var model: Notebook
    @Environment(\.colorScheme) private var scheme

    // NSH Gallery's primary light and dark colors, with its on-brand ink.
    private var citrus: Color {
        let dark = scheme == .dark
        return Color(.sRGB, red: (dark ? 196 : 198)/255.0, green: (dark ? 236 : 239)/255.0, blue: 106/255.0)
    }
    private let ink = Color(.sRGB, red: 19/255, green: 22/255, blue: 12/255)
    var body: some View {
        NavigationSplitView {
            List(selection: $model.page) {
                Section(label("collection")) {
                    ForEach(Page.allCases) { page in
                        Label {
                            Text(label(page.rawValue))
                        } icon: {
                            Image(systemName: page.symbol)
                                .foregroundStyle(model.page == page ? ink : .secondary)
                                .frame(width: 26, height: 24)
                                .background(model.page == page ? citrus : .clear, in: RoundedRectangle(cornerRadius: 6))
                        }.tag(page)
                    }
                }
            }.navigationSplitViewColumnWidth(min: 170, ideal: 200, max: 260)
        } detail: {
            ZStack {
                // A mounted editor keeps its undo stack, selection and draft when browsing photos.
                NSHView(session: model.editor)
                    .on(Gallery.changed) { model.edited = $0.edited }
                    .onNSHError { model.failure = $0.localizedDescription }
                    .opacity(model.page == .editor ? 1 : 0)
                    .allowsHitTesting(model.page == .editor).accessibilityHidden(model.page != .editor)
                if model.page == .photos {
                    NSHView(session: model.photos)
                        .on(Gallery.selected) { model.photo = $0 }
                        .onNSHError { model.failure = $0.localizedDescription }
                }
            }
            .overlay(alignment: .bottom) { if let failure = model.failure { Text(failure).padding().background(.regularMaterial) } }
            .navigationTitle(label((model.page ?? .editor).rawValue))
            .navigationSubtitle(model.page == .editor && model.edited ? label("edited") : "")
            .toolbar {
                if model.page == .editor {
                    ToolbarItemGroup {
                        ForEach(Format.allCases) { action in
                            Button { model.format(action.rawValue) } label: {
                                Image(systemName: action.symbol)
                                    .foregroundStyle(scheme == .dark ? citrus : ink)
                                    .padding(3)
                                    .background(scheme == .light ? citrus : .clear, in: RoundedRectangle(cornerRadius: 4))
                            }.accessibilityLabel(label(action.rawValue)).help(label(action.rawValue))
                        }
                    }
                }
            }
        }
        .tint(citrus)
        .sheet(item: $model.photo) { photo in
            VStack(alignment: .leading, spacing: 12) {
                if let dir = Bundle.module.url(forResource: "GalleryModule", withExtension: nil),
                   let image = NSImage(contentsOf: dir.appendingPathComponent("assets/photos/\(photo.image).jpg")) {
                    Image(nsImage: image).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 360)
                }
                Text(photo.title).font(.title.bold())
                LabeledContent(label("author"), value: photo.author)
                LabeledContent(label("views"), value: photo.views.formatted())
                HStack {
                    Text(label("credit")).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button(label("close")) { model.photo = nil }
                        .keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).tint(citrus).foregroundStyle(ink)
                }
            }.padding(22).frame(width: 510)
        }
        .frame(minWidth: 700, minHeight: 480)
    }
}

private struct Root: View {
    @State private var model: Notebook?
    @State private var failure: String?
    var body: some View {
        Group {
            if let model { NotebookWindow(model: model) }
            else if let failure { Text(failure).padding() }
            else { ProgressView() }
        }.task {
            guard model == nil && failure == nil else { return }
            do { model = try Notebook() } catch { failure = error.localizedDescription }
        }
    }
}

@main
struct GalleryNotebookApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) private var delegate
    final class Delegate: NSObject, NSApplicationDelegate {
        func applicationDidFinishLaunching(_ notification: Notification) {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
        }
    }
    var body: some Scene {
        WindowGroup(label("title")) { Root() }.defaultSize(width: 1040, height: 710)
    }
}
