import Darwin
import Foundation

/// Removes one thing the user pointed at in "What's big?".
/// Stricter than Cleaner, because these are the user's own folders and not a fixed list.
public struct Remover: Sendable {
    public enum Way: Sendable { case delete, trash }

    let home: String
    private let trash: @Sendable (URL) throws -> Void

    public init() {
        guard let entry = getpwuid(getuid()), let dir = entry.pointee.pw_dir else {
            fatalError("No home folder for the current user")
        }
        self.init(home: String(cString: dir))
    }

    init(home: String, trash: @escaping @Sendable (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }) {
        self.home = home
        self.trash = trash
    }

    /// How this would be removed, or nil when Grub will not touch it.
    public func way(for find: Find) -> Way? {
        // Lowercased because Mac disks usually ignore case.
        let base = home.lowercased() + "/", path = find.path.lowercased()
        guard path.hasPrefix(base) else { return nil }
        let parts = path.dropFirst(base.count).split(separator: "/", omittingEmptySubsequences: false)
        guard let first = parts.first, !parts.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." || $0 == ".git" }) else { return nil }
        guard first != "library", !first.hasPrefix(".") else { return nil }
        let main = ["applications", "desktop", "documents", "downloads", "movies", "music", "pictures", "public"]
        guard parts.count > 1 || !main.contains(String(first)) else { return nil }
        let rebuildable = find.isFolder && !find.containsGit && Explorer.rebuildableNames.contains(find.name)
        return rebuildable ? .delete : .trash
    }

    public func remove(_ find: Find) throws(Refusal) {
        guard let way = way(for: find) else { throw .notAllowed }
        let parent = (find.path as NSString).deletingLastPathComponent
        let folder = open(parent, O_RDONLY | O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC)
        guard folder >= 0 else { throw .unsafeFolder }
        defer { close(folder) }
        var info = stat(), around = stat()
        guard fstatat(folder, find.name, &info, AT_SYMLINK_NOFOLLOW) == 0, fstat(folder, &around) == 0,
              info.st_dev == find.device, info.st_ino == find.inode,
              (info.st_mode & S_IFMT == S_IFDIR) == find.isFolder else { throw .changedSinceScan }
        guard info.st_uid == getuid(), info.st_dev == around.st_dev else { throw .notAllowed }

        switch way {
        case .delete:
            guard removefileat(folder, find.name, nil, removefile_flags_t(REMOVEFILE_RECURSIVE)) == 0 else { throw .failed(errno) }
        case .trash:
            do { try trash(URL(fileURLWithPath: find.path)) } catch {
                throw .failed(Int32(truncatingIfNeeded: (error as NSError).code))
            }
        }
    }
}

extension Survey {
    public init(sample root: Find, contents: [Find]) {
        self.init(root: root, contents: [root.path: contents])
    }

    /// Takes something out of the results, along with its share of every folder above it.
    public mutating func forget(_ gone: Find) {
        func holds(_ find: Find) -> Bool { gone.path.hasPrefix(find.path == "/" ? "/" : find.path + "/") }
        func shrink(_ find: inout Find) {
            find.bytes = max(0, find.bytes - gone.bytes)
            find.rebuildable = max(0, find.rebuildable - gone.rebuildable)
        }
        if holds(root) { shrink(&root) }
        for (folder, finds) in contents {
            if folder == gone.path || folder.hasPrefix(gone.path + "/") { contents[folder] = nil; continue }
            guard finds.contains(where: { $0.path == gone.path || holds($0) }) else { continue }
            contents[folder] = finds.filter { $0.path != gone.path }.map { find in
                var find = find
                if holds(find) { shrink(&find) }
                return find
            }.sorted { $0.bytes > $1.bytes }
        }
    }
}
