import SwiftUI

struct Sidebar: View {
    let model: EditorView.ViewModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.controlActiveState) private var windowState
    @FocusState private var listFocused: Bool
    @State private var editingFolder = false
    @State private var folderToRename: NoteFolder?
    @State private var folderToDelete: NoteFolder?
    @State private var name = ""

    var body: some View {
        List(selection: Binding<FolderSelection?>(get: { model.group }, set: { if let value = $0 { model.setGroup(value) } })) {
            Section("On My Mac") {
                row(.all, "All Notes", "tray.circle.fill")
                row(.notes, "Notes", "folder.circle.fill")
                ForEach(model.library.folders) { folder in
                    row(.folder(folder.id), folder.name, "folder.circle.fill")
                        .contextMenu {
                            Button("Rename", systemImage: "pencil") {
                                folderToRename = folder
                                name = folder.name
                                editingFolder = true
                            }
                            .labelStyle(.titleAndIcon)
                            Button("Delete", systemImage: "trash", role: .destructive) { folderToDelete = folder }
                                .labelStyle(.titleAndIcon)
                        }
                }
                row(.code, "Code Notes", "chevron.left.forwardslash.chevron.right")
                row(.canvases, "Canvases", "pencil.circle.fill")
                row(.trash, "Recently Deleted", "trash.circle.fill")
            }
        }
        .listStyle(.sidebar)
        .focused($listFocused)
        .scrollContentBackground(.hidden)
        .background(NotesTheme.sidebar.ignoresSafeArea())
        .navigationSplitViewColumnWidth(min: 145, ideal: 190, max: 290)
        .toolbar {
            ToolbarItem(id: "folders.new") {
                Button { folderToRename = nil; name = ""; editingFolder = true } label: { Label("Folder", systemImage: "folder.badge.plus") }
                    .buttonBorderShape(.circle)
                    .help("Add a folder")
            }
        }
        .alert(folderToRename == nil ? "Folder" : "Rename Folder", isPresented: $editingFolder) {
            TextField("Folder name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button(folderToRename == nil ? "Create" : "Rename") {
                if let folderToRename { model.renameFolder(folderToRename.id, to: name) }
                else { model.addFolder(named: name) }
            }
            .disabled(model.busy || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .alert("Delete Folder?", isPresented: Binding(get: { folderToDelete != nil },
                                                     set: { if !$0 { folderToDelete = nil } }),
               presenting: folderToDelete) { folder in
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { model.deleteFolder(folder.id) }
        } message: { folder in
            Text("Notes in “\(folder.name)” will move to Notes.")
        }
    }

    private func row(_ group: FolderSelection, _ title: String, _ symbol: String) -> some View {
        let active = listFocused && windowState != .inactive && model.group == group
        let ink: Color = scheme == .dark ? .black : .white
        // The selected row can use the accent as its fill. Give its accent glyph an opaque backing.
        let iconBackground = model.group == group ? NotesTheme.sidebar : NotesTheme.citrus.opacity(0.24)
        let count = model.library.notes.filter(group.includes).count
        return HStack(spacing: 7) {
            if group == .code {
                ZStack {
                    Circle().fill(iconBackground)
                    Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(NotesTheme.citrus)
                }.frame(width: 19, height: 19)
            } else {
                Image(systemName: symbol).font(.system(size: 19))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(NotesTheme.citrus, iconBackground)
                    .frame(width: 19)
            }
            Text(title).lineLimit(1).foregroundStyle(active ? ink : .primary)
            Spacer(minLength: 2)
            if count > 0 { Text(count.formatted()).font(.caption).foregroundStyle(active ? ink : .secondary) }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(count.formatted())
        .tag(group)
    }
}

struct NoteList: View {
    let model: EditorView.ViewModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.controlActiveState) private var windowState
    @FocusState private var listFocused: Bool
    @State private var columnWidth: CGFloat = 265

    enum Period: String, CaseIterable {
        case today = "Today", yesterday = "Yesterday", week = "Previous 7 Days", month = "Previous 30 Days", older = "Older"
        static func containing(_ date: Date, today: Date, calendar: Calendar) -> Self {
            let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: today).day ?? 0
            return switch days {
            case ...0: .today
            case 1: .yesterday
            case 2...7: .week
            case 8...30: .month
            default: .older
            }
        }
    }

    var body: some View {
        let notes = model.visibleNotes
        let calendar = Calendar.autoupdatingCurrent
        let today = calendar.startOfDay(for: Date())
        let groups = Dictionary(grouping: notes) { Period.containing($0.modified, today: today, calendar: calendar) }
        List(selection: Binding<UUID?>(get: { model.activeNote?.id }, set: { if let id = $0 { model.select(id, focusEditor: false) } })) {
            ForEach(Period.allCases, id: \.self) { period in
                if let rows = groups[period] {
                    Section {
                        ForEach(rows) { note in noteRow(note, period: period) }
                    } header: { Text(period.rawValue).font(.headline) }
                }
            }
        }
        .contextMenu(forSelectionType: UUID.self) { ids in
            if let id = ids.first, let note = model.library.notes.first(where: { $0.id == id }) {
                if note.deletedAt == nil {
                    Menu {
                        Button("Notes", systemImage: "folder") { model.move(id, to: nil) }
                            .labelStyle(.titleAndIcon)
                        ForEach(model.library.folders) { folder in
                            Button(folder.name, systemImage: "folder") { model.move(id, to: folder.id) }
                                .labelStyle(.titleAndIcon)
                        }
                    } label: { Label("Move", systemImage: "folder") }
                        .labelStyle(.titleAndIcon)
                    Button("Duplicate", systemImage: "plus.square.on.square") { model.duplicate(id) }
                        .labelStyle(.titleAndIcon)
                    Button("Remove", systemImage: "trash") { model.toggleTrash(id) }
                        .labelStyle(.titleAndIcon)
                } else {
                    Button("Restore", systemImage: "arrow.uturn.backward") { model.toggleTrash(id) }
                        .labelStyle(.titleAndIcon)
                }
            }
        }
        .listStyle(.inset)
        .focused($listFocused)
        .scrollContentBackground(.hidden)
        .navigationTitle(Text(model.groupName))
        .navigationSubtitle( Text(model.visibleNotes.count  == 1 ? "1 note" : "\(model.visibleNotes.count) notes"))
        .background(NotesTheme.chrome.ignoresSafeArea())
        .safeAreaInset(edge: .top) {
            if model.findingNotes {
                HStack {
                    NotesSearchField(model: model)
                    Button("Done") {
                        model.findingNotes = false
                        model.setSearch("")
                    }
                }
                .padding(8)
            }
        }
        .overlay { if notes.isEmpty { Text(model.search.isEmpty ? "No notes" : "No results").foregroundStyle(.secondary) } }
        .navigationSplitViewColumnWidth(min: 200, ideal: 265, max: 420)
//        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { columnWidth = $0 }
        .toolbar {

            ToolbarItem(id: "notes.create", placement: .primaryAction) {
                Menu {
                    Button("Note", systemImage: "note.text") { model.create(language: nil) }
                        .labelStyle(.titleAndIcon)
                    Button("Canvas", systemImage: "pencil.and.scribble") { model.create(language: .canvas) }
                        .labelStyle(.titleAndIcon)
                    Button("Code Note", systemImage: "chevron.left.forwardslash.chevron.right") { model.create(language: .rust) }
                        .labelStyle(.titleAndIcon)
                } label: { Label("Note", systemImage: "square.and.pencil") }
                primaryAction: { model.create(language: nil) }

                .buttonBorderShape(.circle)
                .disabled(!model.canCreate)
                .help("Create a note, canvas, or code document")
            }
        }
    }

    /// Builds a single note row. Every string and symbol is resolved into a typed local
    /// first so the view tree itself stays trivial for the type checker.
    private func noteRow(_ note: Note, period: Period) -> some View {
        let active = listFocused && windowState != .inactive && model.activeNote?.id == note.id
        let ink: Color = scheme == .dark ? .black : .white
        let primary: Color = active ? ink : .primary
        let secondary: Color = active ? ink : .secondary
        let timestamp: String = period == .today
            ? note.modified.formatted(date: .omitted, time: .shortened)
            : note.modified.formatted(date: .numeric, time: .omitted)
        let preview: String = note.content?.preview.nilIfEmpty ?? "No additional text"
        let kind: String = note.language?.title ?? model.library.name(of: note.folderID)
        let symbol: String
        switch note.language {
        case .canvas: symbol = "pencil.tip"
        case nil: symbol = "folder"
        default: symbol = "chevron.left.forwardslash.chevron.right"
        }
        return VStack(alignment: .leading, spacing: 4) {
            Text(note.title).font(.headline).lineLimit(1).foregroundStyle(primary)
            HStack(spacing: 5) {
                Text(timestamp).fixedSize()
                Text(preview).lineLimit(1)
            }
            .font(.callout)
            .foregroundStyle(secondary)
            Label(kind, systemImage: symbol)
                .font(.caption)
                .foregroundStyle(secondary)
        }
        .padding(.vertical, 5)
        .tag(note.id)

    }

    private func heading(count: Int) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(model.groupName).font(.headline).lineLimit(1)
            Text(count == 1 ? "1 note" : "\(count) notes")
                .font(.caption).foregroundStyle(.secondary)
        }

    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
