import AppKit
import GrubCore
import Observation
import SwiftUI

@MainActor @Observable
final class BigFinder {
    var trail: [Find] = []
    var looking = false
    var closed = 0
    private var survey: Survey?
    private var early: [Find] = []
    private var job: Task<Void, Never>?

    var total: Int64 { trail.last?.bytes ?? 0 }
    var rows: [Find] {
        if looking { return early.sorted { $0.bytes > $1.bytes } }
        return trail.last.flatMap { survey?.contents[$0.path] } ?? []
    }
    func canOpen(_ find: Find) -> Bool { !looking && survey?.contents[find.path] != nil }

    func choose() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.showsHiddenFiles = true
        panel.prompt = "Look inside"
        if let home = getpwuid(getuid())?.pointee.pw_dir { panel.directoryURL = URL(fileURLWithPath: String(cString: home)) }
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        job?.cancel()
        job = Task { await survey(url.path) }
    }

    func stop() { job?.cancel() }

    func survey(_ path: String) async {
        (looking, early, survey, closed, trail) = (true, [], nil, 0, [Find(path: path, isFolder: true)])
        let result = await Explorer().survey(path) { find in
            Task { @MainActor in if self.looking, self.trail.first?.path == path { self.early.append(find) } }
        }
        guard trail.first?.path == path else { return }
        looking = false
        if Task.isCancelled { trail = []; return }
        (survey, closed, trail) = (result, result.closed, [result.root])
    }
}

/// Plain-words notes on what something is and whether its size is normal.
func explain(_ find: Find) -> String {
    let known: [String: String] = [
        "node_modules": "Installed packages, comes back with an install", ".git": "Project history, keep it",
        "DerivedData": "Xcode builds, safe to rebuild", "Library": "App data, look inside before touching anything",
        "group.net.whatsapp.WhatsApp.shared": "WhatsApp chats and media, clear it inside WhatsApp",
        "HUAQ24HBR6.dev.orbstack": "OrbStack containers and their data", "com.docker.docker": "Docker containers and their data",
        "Docker.raw": "Docker’s whole disk, may hold databases", "vm_bundles": "A virtual machine an app runs in",
        "MobileSync": "iPhone and iPad backups", "JetBrains": "Editor files, may hold your local edit history",
        ".nvm": "Node versions", ".codex": "Codex sessions and worktrees", ".Trash": "The Trash",
        "Photos Library.photoslibrary": "Your photo library",
    ]
    var notes: [String] = []
    if let note = known[find.name] { notes.append(note) } else if find.isProject {
        let share = Double(find.rebuildable) / Double(max(find.bytes, 1))
        notes.append(share > 0.5 ? "Project, normal: \(size(find.rebuildable)) is packages and builds"
            : find.bytes > 2_000_000_000 ? "Project, unusually big: only \(size(find.rebuildable)) is packages and builds" : "Project")
    } else if find.isFolder, find.rebuildable > find.bytes / 5 {
        notes.append("\(size(find.rebuildable)) is packages and builds")
    }
    if let changed = find.changed, Date().timeIntervalSince(changed) > 90 * 86_400 {
        notes.append("untouched for \(Int(Date().timeIntervalSince(changed) / 86_400 / 30)) months")
    }
    let text = notes.joined(separator: ", ")
    return text.prefix(1).uppercased() + text.dropFirst()
}

struct BigWindow: View {
    static let title = "What’s big?"
    let finder: BigFinder

    var body: some View {
        if finder.trail.isEmpty {
            VStack(spacing: 16) {
                GrubView(mood: .idle, fullness: 0.6).frame(width: 340, height: 190)
                Text("Show me a folder. I’ll sniff out the big stuff.").font(.system(.title3, design: .rounded, weight: .semibold))
                Button("Choose a folder") { finder.choose() }.buttonStyle(BigButton(color: plum)).frame(width: 240)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).frame(minWidth: 460, minHeight: 420)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                header.padding(16)
                Divider()
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(finder.rows) { BigRow(find: $0, largest: finder.rows.first?.bytes ?? 1, finder: finder) }
                    }
                    .padding(10)
                    if !finder.looking && finder.rows.isEmpty { Text("Only small stuff in here.").padding(30) }
                }
                if finder.closed > 0 {
                    Text("macOS kept \(finder.closed) folders closed, so some sizes are too low.").font(.callout).foregroundStyle(.secondary).padding(12)
                }
            }
            .frame(minWidth: 460, minHeight: 420)
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            if finder.trail.count > 1 {
                Button { finder.trail.removeLast() } label: { Image(systemName: "chevron.left").frame(width: 28, height: 28).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel("Back")
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(finder.trail.last?.name ?? "").font(.system(.title2, design: .rounded, weight: .bold)).lineLimit(1).truncationMode(.middle)
                Text(finder.looking ? "Sniffing around…" : size(finder.total)).monospacedDigit().foregroundStyle(.secondary)
            }
            Spacer()
            if finder.looking { Button("Stop") { finder.stop() } } else { Button("Choose another") { finder.choose() } }
        }
    }
}

private struct BigRow: View {
    let find: Find, largest: Int64, finder: BigFinder
    @State private var hovering = false

    var body: some View {
        let note = explain(find), opens = finder.canOpen(find)
        HStack(spacing: 4) {
            Button { if opens { finder.trail.append(find) } } label: {
                HStack(spacing: 12) {
                    Image(systemName: find.isFolder ? "folder.fill" : "doc.fill").foregroundStyle(plum).frame(width: 20)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(find.name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 12)
                            Text(size(find.bytes)).fontWeight(.semibold).monospacedDigit()
                        }
                        if !note.isEmpty { Text(note).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                        GeometryReader { area in
                            let width = area.size.width * Double(find.bytes) / Double(max(largest, 1))
                            RoundedRectangle(cornerRadius: 2).fill(plum.opacity(0.75)).frame(width: max(width, 3))
                        }
                        .frame(height: 4)
                    }
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary).opacity(opens ? 1 : 0)
                }
                .padding(.vertical, 8).padding(.leading, 8).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: find.path)]) } label: {
                Image(systemName: "magnifyingglass").frame(width: 30, height: 30).contentShape(Rectangle())
            }
            .buttonStyle(.plain).foregroundStyle(.secondary).help("Show in Finder").accessibilityLabel("Show \(find.name) in Finder")
        }
        .background(Color.primary.opacity(hovering ? 0.06 : 0), in: RoundedRectangle(cornerRadius: 8))
        .onHover { hovering = $0 }
    }
}
