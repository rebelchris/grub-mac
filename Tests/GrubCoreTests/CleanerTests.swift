import Foundation
import Testing
@testable import GrubCore

/// Every test works in its own throwaway home folder.
final class Home {
    let path: String
    init() throws {
        let raw = FileManager.default.temporaryDirectory.appendingPathComponent("grub-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: raw, withIntermediateDirectories: true)
        path = String(cString: realpath(raw.path, nil))
    }
    deinit { try? FileManager.default.removeItem(atPath: path) }
    func file(_ p: String, _ text: String = "junk") throws {
        let url = URL(fileURLWithPath: "\(path)/\(p)")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }
    func link(_ p: String, to target: String) throws {
        try FileManager.default.createSymbolicLink(atPath: "\(path)/\(p)", withDestinationPath: "\(path)/\(target)")
    }
    func has(_ p: String) -> Bool { FileManager.default.fileExists(atPath: "\(path)/\(p)") }
}

let cache = Place(id: "t", name: "t", path: "Caches/tool", ownerBundleID: "app.owner")
let installers = Place(id: "i", name: "i", path: "Downloads", rule: .installers(minimumAgeDays: 14))

@Test func eatsOnlyWhatIsInsideThePlace() throws {
    let home = try Home()
    try home.file("Caches/tool/a/deep/file"); try home.file("Caches/other/keep")
    let cleaner = Cleaner(home: home.path)
    let found = cleaner.scan(cache)
    #expect(found.map(\.name) == ["a"])
    #expect(found[0].bytes > 0)
    #expect(cleaner.eat(found).eaten.count == 1)
    #expect(!home.has("Caches/tool/a") && home.has("Caches/tool") && home.has("Caches/other/keep"))
}

@Test func doesNotFollowLinksInsideAMeal() throws {
    let home = try Home()
    try home.file("precious/photo"); try home.file("Caches/tool/a/x")
    try home.link("Caches/tool/a/escape", to: "precious")
    let cleaner = Cleaner(home: home.path)
    #expect(cleaner.eat(cleaner.scan(cache)).eaten.count == 1)
    #expect(home.has("precious/photo"))
}

@Test func ignoresTopLevelLinks() throws {
    let home = try Home()
    try home.file("precious/photo"); try home.file("Caches/tool/a")
    try home.link("Caches/tool/escape", to: "precious")
    #expect(Cleaner(home: home.path).scan(cache).map(\.name) == ["a"])
}

@Test func refusesALinkedPlaceOrParent() throws {
    for linked in ["Caches/tool", "Caches"] {
        let home = try Home()
        try home.file("precious/tool/photo")
        if linked == "Caches" { try home.link("Caches", to: "precious") } else {
            try home.file("Caches/x"); try home.link("Caches/tool", to: "precious/tool")
        }
        #expect(Cleaner(home: home.path).scan(cache).isEmpty)
    }
}

@Test func refusesWhenTheFolderIsSwappedForALinkAfterScan() throws {
    let home = try Home()
    try home.file("Caches/tool/a"); try home.file("precious/a")
    let cleaner = Cleaner(home: home.path)
    let found = cleaner.scan(cache)
    try FileManager.default.moveItem(atPath: home.path + "/Caches/tool", toPath: home.path + "/moved")
    try home.link("Caches/tool", to: "precious")
    #expect(cleaner.eat(found).refused.first?.reason == .unsafeFolder)
    #expect(home.has("precious/a"))
}

@Test func refusesAnItemReplacedAfterScan() throws {
    let home = try Home()
    try home.file("Caches/tool/a")
    let cleaner = Cleaner(home: home.path)
    let found = cleaner.scan(cache)
    try home.file("new"); try FileManager.default.moveItem(atPath: home.path + "/Caches/tool/a", toPath: home.path + "/old")
    try FileManager.default.moveItem(atPath: home.path + "/new", toPath: home.path + "/Caches/tool/a")
    #expect(cleaner.eat(found).refused.first?.reason == .changedSinceScan)
    #expect(home.has("Caches/tool/a"))
}

@Test(arguments: ["..", ".", "", "../other", "/etc", "a/b"])
func refusesNamesThatAreNotDirectChildren(name: String) throws {
    let home = try Home()
    try home.file("Caches/tool/a/b"); try home.file("Caches/other/keep")
    let bad = Morsel(place: cache, name: name, bytes: 0, device: 0, inode: 0, type: 0)
    #expect(Cleaner(home: home.path).eat([bad]).refused.first?.reason == .unsafeName)
    #expect(home.has("Caches/other/keep") && home.has("Caches/tool/a/b"))
}

@Test func waitsWhileTheOwnerIsOpen() throws {
    let home = try Home()
    try home.file("Caches/tool/a")
    let cleaner = Cleaner(home: home.path, isRunning: { $0 == "app.owner" })
    #expect(cleaner.eat(cleaner.scan(cache)).refused.first?.reason == .ownerRunning)
    #expect(home.has("Caches/tool/a"))
}

@Test func onlyOldInstallersCount() throws {
    let home = try Home()
    for f in ["App.dmg", "Tool.PKG", "tax.pdf", "photos.zip", "folder.pkg/inner"] { try home.file("Downloads/" + f) }
    #expect(Cleaner(home: home.path).scan(installers).isEmpty)
    let later = Cleaner(home: home.path, now: { Date().addingTimeInterval(15 * 86_400) })
    #expect(Set(later.scan(installers).map(\.name)) == ["App.dmg", "Tool.PKG"])
}

@Test func everyPlaceIsNarrowAndMatchesTheSandbox() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let data = try Data(contentsOf: root.appendingPathComponent("Support/Grub.entitlements"))
    let plist = try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    let allowed = try #require(plist["com.apple.security.temporary-exception.files.home-relative-path.read-write"] as? [String])
    let caches = Place.all.filter { $0.rule == .cache }
    #expect(Set(allowed) == Set(caches.map { "/\($0.path)/" }))
    #expect(plist["com.apple.security.app-sandbox"] as? Bool == true)
    #expect(!plist.keys.contains { $0.contains("network") })
    #expect(plist["com.apple.security.files.user-selected.read-only"] as? Bool == true)
    #expect(!plist.keys.contains("com.apple.security.files.user-selected.read-write"))
    #expect(plist["com.apple.security.temporary-exception.apple-events"] as? [String] == ["com.apple.finder"])
    for place in Place.all {
        #expect(!place.path.hasPrefix("/") && !place.path.contains(".."))
        if place.rule == .cache { #expect(place.path.split(separator: "/").count >= 2) }
    }
}
