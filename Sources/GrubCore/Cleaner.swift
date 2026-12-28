import Darwin
import Foundation

/// Something Grub found, with the identity it had when it was shown to the user.
public struct Morsel: Identifiable, Sendable, Hashable {
    public let place: Place
    public let name: String
    public let bytes: Int64
    let device: dev_t
    let inode: ino_t
    let type: mode_t

    public var id: String { place.id + "/" + name }
}

public enum Disposal: Sendable { case trash, permanent }

public enum Refusal: Error, Equatable, Sendable {
    case unsafeFolder, unsafeName, changedSinceScan, ownerRunning, notAllowed
    case failed(Int32)
}

public struct Meal: Sendable {
    public init() {}
    public var eaten: [Morsel] = []
    public var refused: [(morsel: Morsel, reason: Refusal)] = []
    public var bytes: Int64 { eaten.reduce(0) { $0 + $1.bytes } }
}

public struct Cleaner: Sendable {
    let home: String
    let now: @Sendable () -> Date
    let isRunning: @Sendable (String) -> Bool

    public init(isRunning: @escaping @Sendable (String) -> Bool) {
        // Not NSHomeDirectory(): inside the sandbox that is the app's container.
        guard let entry = getpwuid(getuid()), let dir = entry.pointee.pw_dir else {
            fatalError("No home folder for the current user")
        }
        self.init(home: String(cString: dir), isRunning: isRunning)
    }

    init(home: String, now: @escaping @Sendable () -> Date = { Date() },
         isRunning: @escaping @Sendable (String) -> Bool = { _ in false }) {
        self.home = home
        self.now = now
        self.isRunning = isRunning
    }

    public func ownerIsRunning(_ place: Place) -> Bool {
        place.ownerBundleID.map(isRunning) ?? false
    }

    // MARK: Look

    public func scan(_ place: Place) -> [Morsel] {
        guard let folder = try? open(place) else { return [] }
        defer { close(folder) }
        return names(in: folder).compactMap { name in
            guard let info = try? inspect(name, in: folder, of: place) else { return nil }
            return Morsel(place: place, name: name, bytes: size(of: "\(root(place))/\(name)"),
                          device: info.st_dev, inode: info.st_ino, type: info.st_mode & S_IFMT)
        }
        .sorted { $0.bytes > $1.bytes }
    }

    // MARK: Eat

    public func eat(_ morsels: [Morsel], disposal: Disposal) -> Meal {
        var meal = Meal()
        for morsel in morsels {
            do {
                try eat(morsel, disposal: disposal)
                meal.eaten.append(morsel)
            } catch {
                meal.refused.append((morsel, error))
            }
        }
        return meal
    }

    private func eat(_ morsel: Morsel, disposal: Disposal) throws(Refusal) {
        guard !ownerIsRunning(morsel.place) else { throw .ownerRunning }
        let folder = try open(morsel.place)
        defer { close(folder) }

        let info = try inspect(morsel.name, in: folder, of: morsel.place)
        guard info.st_dev == morsel.device, info.st_ino == morsel.inode,
              info.st_mode & S_IFMT == morsel.type else { throw .changedSinceScan }

        switch disposal {
        case .permanent:
            // Relative to the folder we already hold open, so swapping a parent
            // folder cannot redirect it. Links inside are removed, not followed.
            let flags = removefile_flags_t(REMOVEFILE_RECURSIVE)
            guard removefileat(folder, morsel.name, nil, flags) == 0 else { throw .failed(errno) }
        case .trash:
            let url = URL(fileURLWithPath: "\(root(morsel.place))/\(morsel.name)")
            do { try FileManager.default.trashItem(at: url, resultingItemURL: nil) } catch {
                throw .failed(Int32(truncatingIfNeeded: (error as NSError).code))
            }
        }
    }

    // MARK: Checks

    private func root(_ place: Place) -> String { "\(home)/\(place.path)" }

    /// Opens the folder, refusing if any part of its path is a symbolic link.
    private func open(_ place: Place) throws(Refusal) -> Int32 {
        let fd = Darwin.open(root(place), O_RDONLY | O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC)
        guard fd >= 0 else { throw .unsafeFolder }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_uid == getuid() else {
            close(fd)
            throw .unsafeFolder
        }
        return fd
    }

    private func inspect(_ name: String, in folder: Int32, of place: Place) throws(Refusal) -> stat {
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/"), !name.contains("\0")
        else { throw .unsafeName }
        var info = stat(), parent = stat()
        guard fstatat(folder, name, &info, AT_SYMLINK_NOFOLLOW) == 0, fstat(folder, &parent) == 0
        else { throw .changedSinceScan }
        let type = info.st_mode & S_IFMT
        guard type == S_IFREG || type == S_IFDIR, info.st_uid == getuid(),
              info.st_dev == parent.st_dev else { throw .notAllowed }

        switch place.rule {
        case .cache:
            guard name != ".DS_Store" else { throw .notAllowed }
        case .installers(let days):
            let suffix = (name as NSString).pathExtension.lowercased()
            let newest = max(info.st_mtimespec.tv_sec, info.st_birthtimespec.tv_sec)
            let age = now().timeIntervalSince1970 - Double(newest)
            guard type == S_IFREG, suffix == "dmg" || suffix == "pkg",
                  age >= Double(days) * 86_400 else { throw .notAllowed }
        }
        return info
    }

    private func names(in folder: Int32) -> [String] {
        let copy = dup(folder)
        guard copy >= 0 else { return [] }
        guard let dir = fdopendir(copy) else { close(copy); return [] }
        defer { closedir(dir) }
        var found: [String] = []
        while let entry = readdir(dir) {
            let name = withUnsafePointer(to: &entry.pointee.d_name) {
                $0.withMemoryRebound(to: CChar.self, capacity: Int(NAME_MAX) + 1) { String(cString: $0) }
            }
            if name != "." && name != ".." { found.append(name) }
        }
        return found
    }

    /// Disk space in use. Never follows links or leaves the volume.
    private func size(of path: String) -> Int64 {
        guard let start = strdup(path) else { return 0 }
        defer { free(start) }
        var paths: [UnsafeMutablePointer<CChar>?] = [start, nil]
        guard let tree = fts_open(&paths, FTS_PHYSICAL | FTS_XDEV | FTS_NOCHDIR, nil) else { return 0 }
        defer { fts_close(tree) }
        var total: Int64 = 0
        while let entry = fts_read(tree) {
            let kind = Int32(entry.pointee.fts_info)
            if kind != FTS_DP, let info = entry.pointee.fts_statp { total += info.pointee.st_blocks * 512 }
        }
        return total
    }
}

extension Morsel {
    /// Sample data only. Its made-up identity never matches a real file, so it cannot be eaten.
    public init(sample name: String, in place: Place, bytes: Int64) {
        self.init(place: place, name: name, bytes: bytes, device: 0, inode: 0, type: 0)
    }
}
