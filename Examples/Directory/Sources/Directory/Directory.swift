import AppKit
import SwiftUI
import NSHUI

private struct LaunchError: LocalizedError { var errorDescription: String? { text("renderer_error") } }

private enum Guide: NSHContract {
    struct Park: Encodable { let id, name, state, place, note, credit: String }
    struct Display: Encodable { let selected: String; let visible: [String]; let dark: Bool }
    struct Arguments: Encodable { let pane: String; let parks: [Park]; let labels: [String: String]; let initial: Display }
    struct Choice: Decodable { let id: String }
    struct Ready: Decodable { let pane: String }
    static let update = NSHCommand<Guide, Display>("directory.update")
    static let selected = NSHEvent<Guide, Choice>("park.selected")
    static let ready = NSHEvent<Guide, Ready>("pane.ready")
}

private let labels: [String: String] = {
    guard let url = Bundle.module.url(forResource: "Labels", withExtension: "json"),
          let data = try? Data(contentsOf: url),
          let dictionary = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
    return dictionary
}()
private func text(_ key: String) -> String { labels[key] ?? key }
private enum Collection: String, CaseIterable { case all, saved, west, east }

@MainActor
private final class Library: ObservableObject {
    let parks: [Guide.Park]
    let list, detail: NSHSession<Guide>
    @Published private(set) var selected: String
    @Published private(set) var saved = Set<String>()
    @Published var collection: Collection? = .all { didSet { reconcile() } }
    @Published var problem: String?
    private var dark: Bool
    private var listReady = false, detailReady = false

    init(dark: Bool) throws {
        guard let path = ProcessInfo.processInfo.environment["NSHUI_BRIDGE_PATH"],
              let bridge = dlopen(path, RTLD_NOW | RTLD_LOCAL) else { throw LaunchError() }
        defer { dlclose(bridge) }
        guard dlsym(bridge, "nsh_fieldguide_gpui_renderer") != nil else { throw LaunchError() }
        self.dark = dark
        let ids = ["yose","zion","grte","arch","acad"]
        parks = ids.map { id in
            Guide.Park(id: id, name: text(id+".name"), state: text(id+".state"),
                       place: text(id+".place"), note: text(id+".note"), credit: text(id+".credit"))
        }
        selected = ids[0]
        let module = try NSHBundle<Guide>(resource: "FieldGuide", in: .module)
        let initial = Guide.Display(selected: ids[0], visible: ids, dark: dark)
        list = try module.makeSession(arguments: .init(pane: "list", parks: parks, labels: labels, initial: initial))
        detail = try module.makeSession(arguments: .init(pane: "detail", parks: parks, labels: labels, initial: initial))
    }

    var visible: [String] { parks.map(\.id).filter { id in
        switch collection ?? .all {
        case .all: return true
        case .saved: return saved.contains(id)
        case .west: return id != "acad"
        case .east: return id == "acad"
        }
    }}
    private var display: Guide.Display { .init(selected: selected, visible: visible, dark: dark) }

    func ready(_ pane: String) {
        if pane == "list" { listReady = true } else { detailReady = true }
        publish()
    }
    func choose(_ id: String) { guard visible.contains(id) else { return }; selected = id; publish() }
    func toggleSaved() {
        guard !selected.isEmpty else { return }
        if !saved.insert(selected).inserted { saved.remove(selected) }
        reconcile()
    }
    func appearance(dark: Bool) { self.dark = dark; publish() }
    private func reconcile() { if !visible.contains(selected) { selected = visible.first ?? "" }; publish() }
    private func publish() {
        do {
            if listReady { try list.send(Guide.update, display) }
            if detailReady { try detail.send(Guide.update, display) }
        } catch { problem = error.localizedDescription }
    }
}

private struct GuideWindow: View {
    @ObservedObject var library: Library
    @State private var layers = false
    @Environment(\.colorScheme) private var appearance
    private func row(_ item: Collection, icon: String) -> some View {
        Label(text(item.rawValue), systemImage: icon)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { library.collection = item }
            .tag(item)
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $library.collection) {
                Section(text("library")) {
                    row(.all, icon: "photo.on.rectangle.angled")
                    row(.saved, icon: "bookmark").badge(library.saved.count)
                }
                Section(text("regions")) {
                    row(.west, icon: "mountain.2")
                    row(.east, icon: "water.waves")
                }
            }
            .listStyle(.sidebar)
            .navigationTitle(text("title"))
            .navigationSplitViewColumnWidth(min: 145, ideal: 170, max: 235)
        } content: {
            NSHView(session: library.list)
                .on(Guide.ready) { library.ready($0.pane) }
                .on(Guide.selected) { library.choose($0.id) }
                .onNSHError { library.problem = $0.localizedDescription }
                .navigationTitle(text((library.collection ?? .all).rawValue))
                .navigationSplitViewColumnWidth(min: 195, ideal: 230, max: 305)
        } detail: {
            NSHView(session: library.detail)
                .on(Guide.ready) { library.ready($0.pane) }
                .onNSHError { library.problem = $0.localizedDescription }
                .frame(minWidth: 370)
                .toolbar {
                    Button { library.toggleSaved() } label: {
                        Image(systemName: library.saved.contains(library.selected) ? "bookmark.fill" : "bookmark")
                    }.disabled(library.selected.isEmpty)
                        .accessibilityLabel(text(library.saved.contains(library.selected) ? "unsave" : "save"))
                        .help(text(library.saved.contains(library.selected) ? "unsave" : "save"))
                    Button { layers.toggle() } label: { Image(systemName: "info.circle") }
                        .accessibilityLabel(text("layers")).help(text("layers"))
                        .popover(isPresented: $layers) {
                            Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 9) {
                                GridRow { Text(text("chrome")); Text(text("swiftui")).foregroundStyle(.secondary) }
                                GridRow { Text(text("content")); Text(text("gpui")).foregroundStyle(.secondary) }
                            }.font(.callout).padding(16)
                        }
                }
        }
        .navigationSplitViewStyle(.balanced)
        .onChange(of: appearance) { _, value in library.appearance(dark: value == .dark) }
        .overlay(alignment: .bottom) { if let problem = library.problem { Text(problem).padding(6).background(.regularMaterial) } }
    }
}

private struct Root: View {
    @Environment(\.colorScheme) private var scheme
    @State private var library: Library?
    @State private var error: String?
    var body: some View {
        Group {
            if let library { GuideWindow(library: library) }
            else if let error { Text(error) }
            else { ProgressView() }
        }.task {
            guard library == nil else { return }
            do { library = try Library(dark: scheme == .dark) }
            catch { self.error = error.localizedDescription }
        }
    }
}

@main
struct FieldGuideApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) private var delegate
    final class Delegate: NSObject, NSApplicationDelegate {
        func applicationDidFinishLaunching(_ notification: Notification) {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
        }
    }
    var body: some Scene {
        WindowGroup(text("title")) { Root().frame(minWidth: 760, minHeight: 520) }
            .defaultSize(width: 1010, height: 605)
    }
}
