import Darwin
import Foundation

/// A file or folder and what is known about it.
public struct Find: Identifiable, Sendable, Hashable {
    public let path: String
    public var bytes: Int64 = 0
    /// The part that tools can download or build again, such as node_modules.
    public var rebuildable: Int64 = 0
    /// When a file inside last changed.
    public var changed: Date?
    public var isFolder = false
    public var isProject = false
    /// Has a git repository somewhere inside, which may hold work that is nowhere else.
    public var containsGit = false
    var device: dev_t = 0
    var inode: ino_t = 0

    public init(path: String, bytes: Int64 = 0, changed: Date? = nil, isFolder: Bool = false) {
        self.path = path
        self.bytes = bytes
        self.changed = changed
        self.isFolder = isFolder
    }

    public var id: String { path }
    public var name: String { (path as NSString).lastPathComponent }
}

public struct Survey: Sendable {
    public var root: Find
    /// The larger things in each folder, biggest first.
    public var contents: [String: [Find]] = [:]
    /// Folders macOS or their permissions kept closed.
    public var closed = 0
}

public struct Explorer: Sendable {
    static let rebuildableNames: Set<String> = [
        "node_modules", ".next", ".nuxt", ".turbo", ".venv", "__pycache__", "Pods", ".build", "DerivedData", ".gradle",
    ]
    let minimum: Int64

    /// Anything smaller than `minimum` counts towards its folder but is not listed.
    public init(minimum: Int64 = 20_000_000) { self.minimum = minimum }

    /// Measures a folder without following links or leaving its disk.
    public func survey(_ path: String, found: @escaping @Sendable (Find) -> Void = { _ in }) async -> Survey {
        await split(path, levels: 3, found: found)
    }

    /// Splits the top levels into separate jobs so the work runs side by side.
    private func split(_ path: String, levels: Int, found: @escaping @Sendable (Find) -> Void) async -> Survey {
        guard levels > 0, let names = try? FileManager.default.contentsOfDirectory(atPath: path) else { return walk(path) }
        var rootInfo = stat()
        guard lstat(path, &rootInfo) == 0 else { return Survey(root: Find(path: path)) }
        let device = rootInfo.st_dev, inode = rootInfo.st_ino, ownBytes = Int64(rootInfo.st_blocks) * 512
        return await withTaskGroup(of: Survey.self) { group in
            for name in names {
                group.addTask(priority: .utility) {
                    let child = path == "/" ? "/\(name)" : "\(path)/\(name)"
                    var info = stat()
                    guard !Task.isCancelled, lstat(child, &info) == 0, info.st_dev == device else { return Survey(root: Find(path: child)) }
                    guard info.st_mode & S_IFMT == S_IFDIR else { return Survey(root: file(child, info)) }
                    return await split(child, levels: levels - 1, found: { _ in })
                }
            }
            var whole = Survey(root: Find(path: path, isFolder: true))
            var top = Level(folder: Find(path: path, bytes: ownBytes, isFolder: true))
            (top.folder.device, top.folder.inode) = (device, inode)
            for await part in group {
                add(part.root, to: &top)
                whole.contents.merge(part.contents) { a, _ in a }
                whole.closed += part.closed
                if part.root.bytes >= minimum { found(part.root) }
            }
            whole.root = finish(top, contents: &whole.contents)
            return whole
        }
    }

    private func walk(_ path: String) -> Survey {
        var survey = Survey(root: Find(path: path, isFolder: true))
        guard let start = strdup(path) else { return survey }
        defer { free(start) }
        var paths: [UnsafeMutablePointer<CChar>?] = [start, nil]
        guard let tree = fts_open(&paths, FTS_PHYSICAL | FTS_XDEV | FTS_NOCHDIR, nil) else { return survey }
        defer { fts_close(tree) }
        var stack: [Level] = []
        while !Task.isCancelled, let entry = fts_read(tree) {
            let kind = Int32(entry.pointee.fts_info)
            switch kind {
            case FTS_D:
                var folder = Find(path: String(cString: entry.pointee.fts_path), isFolder: true)
                if let info = entry.pointee.fts_statp {
                    folder.bytes = Int64(info.pointee.st_blocks) * 512
                    (folder.device, folder.inode) = (info.pointee.st_dev, info.pointee.st_ino)
                }
                stack.append(Level(folder: folder))
            case FTS_DP, FTS_DNR:
                if kind == FTS_DNR { survey.closed += 1 }
                guard let level = stack.popLast() else { continue }
                let folder = finish(level, contents: &survey.contents)
                if stack.isEmpty { survey.root = folder } else { add(folder, to: &stack[stack.count - 1]) }
            case FTS_ERR, FTS_NS, FTS_DC: break
            default:
                guard !stack.isEmpty, let info = entry.pointee.fts_statp else { continue }
                add(file(String(cString: entry.pointee.fts_path), info.pointee), to: &stack[stack.count - 1])
            }
        }
        return survey
    }

    private func file(_ path: String, _ info: stat) -> Find {
        var find = Find(path: path, bytes: Int64(info.st_blocks) * 512,
             changed: info.st_mode & S_IFMT == S_IFREG ? Date(timeIntervalSince1970: Double(info.st_mtimespec.tv_sec)) : nil)
        (find.device, find.inode) = (info.st_dev, info.st_ino)
        return find
    }

    private struct Level {
        var folder: Find
        var kids: [Find] = []
    }

    private func add(_ kid: Find, to level: inout Level) {
        level.folder.bytes += kid.bytes
        level.folder.rebuildable += kid.rebuildable
        // Package files carry odd dates, so they do not count as recent work.
        if let changed = kid.changed, !Self.rebuildableNames.contains(kid.name) {
            level.folder.changed = max(level.folder.changed ?? changed, changed)
        }
        if [".git", "package.json", "go.mod", "Cargo.toml", "Package.swift"].contains(kid.name) { level.folder.isProject = true }
        if kid.name == ".git" || kid.containsGit { level.folder.containsGit = true }
        if kid.bytes >= minimum { level.kids.append(kid) }
    }

    private func finish(_ level: Level, contents: inout [String: [Find]]) -> Find {
        var folder = level.folder
        if Self.rebuildableNames.contains(folder.name) { folder.rebuildable = folder.bytes }
        if !level.kids.isEmpty { contents[folder.path] = level.kids.sorted { $0.bytes > $1.bytes } }
        return folder
    }
}
