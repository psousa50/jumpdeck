import SwiftUI

// MARK: - Model

final class Model: ObservableObject {
    @Published var query = "" { didSet { if query != oldValue { selection = 0 } } }
    @Published var selection = 0
    @Published var entries: [Entry] = []
    @Published var columns = 3
    @Published var error: String?
    @Published var hotkeyDisplay = ""
    @Published var focusTick = 0

    var onOpen: ((Entry) -> Void)?

    struct Section: Identifiable {
        let id: Int
        let title: String?
        var icon: NSImage? = nil
        let range: Range<Int>
    }

    struct Layout {
        var items: [Entry] = []
        var sections: [Section] = []
        var positions: [(row: Int, col: Int)] = []
    }

    /// Cards to show: grouped when the search is empty, ranked when it is not.
    func layout() -> Layout {
        var layout = Layout()
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        if q.isEmpty {
            var start = 0
            for entry in entries {
                if let last = layout.sections.last, last.title == entry.group {
                    layout.sections[layout.sections.count - 1] = Section(id: last.id, title: last.title, icon: last.icon, range: last.range.lowerBound..<(last.range.upperBound + 1))
                } else {
                    layout.sections.append(Section(id: layout.sections.count, title: entry.group, icon: entry.groupIcon, range: start..<(start + 1)))
                }
                layout.items.append(entry)
                start += 1
            }
        } else {
            layout.items = entries.enumerated()
                .compactMap { i, e in Self.score(e, q).map { (i, $0, e) } }
                .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }
                .map { $0.2 }
            layout.sections = [Section(id: 0, title: nil, range: 0..<layout.items.count)]
        }
        var row = 0
        for section in layout.sections {
            for k in 0..<section.range.count { layout.positions.append((row + k / columns, k % columns)) }
            row += (section.range.count + columns - 1) / columns
        }
        return layout
    }

    static func score(_ e: Entry, _ q: String) -> Int? {
        let name = e.name.lowercased()
        if e.alias?.lowercased() == q { return 1000 }
        if name.hasPrefix(q) { return 800 }
        if name.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains(where: { $0.hasPrefix(q) }) { return 600 }
        let haystack = ([name, e.group.lowercased(), e.alias?.lowercased() ?? "", e.subtitle.lowercased()]
            + e.keywords.map { $0.lowercased() }).joined(separator: " ")
        if haystack.contains(q) { return 400 }
        if isSubsequence(q, of: name) { return 200 }
        if isSubsequence(q, of: haystack) { return 100 }
        return nil
    }

    private static func isSubsequence(_ needle: String, of haystack: String) -> Bool {
        var it = haystack.makeIterator()
        return needle.allSatisfy { c in
            while let h = it.next() { if h == c { return true } }
            return false
        }
    }

    func move(by delta: Int) {
        let n = layout().items.count
        guard n > 0 else { return }
        selection = ((selection + delta) % n + n) % n
    }

    func move(rows delta: Int) {
        let l = layout()
        guard !l.items.isEmpty else { return }
        let current = l.positions[min(selection, l.items.count - 1)]
        let row = l.positions.indices.filter { l.positions[$0].row == current.row + delta }
        guard let last = row.last else { return }
        selection = row.first { l.positions[$0].col == current.col } ?? last
    }

    func openSelected() {
        let items = layout().items
        guard items.indices.contains(selection) else { NSSound.beep(); return }
        onOpen?(items[selection])
    }
}

// MARK: - Views

struct LauncherView: View {
    @ObservedObject var model: Model
    @FocusState private var searchFocused: Bool

    var body: some View {
        let layout = model.layout()
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 18))
                    .foregroundStyle(.secondary)
                TextField("Jump to…", text: $model.query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 22))
                    .focused($searchFocused)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)

            Divider()

            if let error = model.error {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text(error).font(.system(size: 12)).textSelection(.enabled)
                    Spacer(minLength: 0)
                }
                .padding(10)
                .background(Color.orange.opacity(0.12))
            }

            if layout.items.isEmpty {
                Spacer()
                Text(model.entries.isEmpty ? "No links yet. Press ⌘, to add some." : "No matches")
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            ForEach(layout.sections) { section in
                                VStack(alignment: .leading, spacing: 8) {
                                    if let title = section.title, !title.isEmpty {
                                        HStack(spacing: 6) {
                                            if let icon = section.icon {
                                                Image(nsImage: icon)
                                                    .resizable()
                                                    .interpolation(.high)
                                                    .aspectRatio(contentMode: .fit)
                                                    .frame(width: 14, height: 14)
                                            }
                                            Text(title.uppercased())
                                                .font(.system(size: 11, weight: .semibold))
                                        }
                                        .foregroundStyle(.secondary)
                                        .padding(.leading, 4)
                                    }
                                    LazyVGrid(
                                        columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: model.columns),
                                        spacing: 8
                                    ) {
                                        ForEach(section.range, id: \.self) { i in
                                            CardView(entry: layout.items[i], selected: i == model.selection)
                                                .id(i)
                                                .onTapGesture {
                                                    model.selection = i
                                                    model.openSelected()
                                                }
                                        }
                                    }
                                }
                            }
                        }
                        .padding(14)
                    }
                    .onChange(of: model.selection) { _, new in proxy.scrollTo(new) }
                }
            }

            Divider()
            HStack(spacing: 14) {
                Text("↩ open")
                Text("←↑↓→ move")
                Text("esc close")
                Text("⌘, edit config")
                Spacer()
                if !model.hotkeyDisplay.isEmpty { Text(model.hotkeyDisplay) }
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .padding(.vertical, 7)
        }
        .frame(minWidth: 268, maxWidth: .infinity, minHeight: 300, maxHeight: .infinity)
        .background(.regularMaterial)
        .onAppear { searchFocused = true }
        .onChange(of: model.focusTick) { searchFocused = true }
    }
}

struct CardView: View {
    let entry: Entry
    let selected: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: entry.icon)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit) // photos and symbols aren't always square
                .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Text(entry.problem ?? entry.subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(entry.problem == nil ? Color.secondary : Color.red)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if let alias = entry.alias, !alias.isEmpty {
                Text(alias)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.primary.opacity(0.08)))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 9)
                .fill(selected ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.045)))
        .overlay(
            RoundedRectangle(cornerRadius: 9)
                .strokeBorder(selected ? Color.accentColor : Color.clear, lineWidth: 1.5))
        .contentShape(Rectangle())
        .help(entry.target.map { $0.isFileURL ? $0.path : $0.absoluteString } ?? "")
    }
}
