import Foundation
import Synchronization
import Testing
@testable import GrubCore

private func look(_ path: String) async -> Survey { await Explorer(minimum: 0).survey(path) }
private func find(_ name: String, in survey: Survey) throws -> Find {
    try #require(survey.contents.values.joined().first { $0.name == name })
}

@Test func packagesAreDeletedAndTheRestIsTrashed() async throws {
    let home = try Home()
    try home.file("www/app/package.json"); try home.file("www/app/node_modules/x/y"); try home.file("precious/photo")
    try home.link("www/app/node_modules/escape", to: "precious")
    let bin = home.path + "/bin"
    try FileManager.default.createDirectory(atPath: bin, withIntermediateDirectories: true)
    let remover = Remover(home: home.path, trash: { try FileManager.default.moveItem(atPath: $0.path, toPath: bin + "/" + $0.lastPathComponent) })
    let survey = await look(home.path + "/www")
    let packages = try find("node_modules", in: survey), app = try find("app", in: survey)
    #expect(remover.way(for: packages) == .delete && remover.way(for: app) == .trash)
    try remover.remove(packages)
    #expect(!home.has("www/app/node_modules") && home.has("precious/photo") && home.has("www/app/package.json"))
    try remover.remove(app)
    #expect(!home.has("www/app") && home.has("bin/app/package.json"))
}

@Test func importantPlacesAreOffLimits() {
    let remover = Remover(home: "/Users/me")
    for path in ["/Users/me", "/Users", "/", "/etc/hosts", "/Users/you/www", "/Users/me/Library", "/Users/me/library/Mail", "/Users/me/.ssh",
                 "/Users/me/.ssh/key", "/Users/me/Documents", "/Users/me/DESKTOP", "/Users/me/www/app/.git", "/Users/me/www/app/.git/objects",
                 "/Users/me/www/../Library", "/Users/me/www//x", "/Users/me/"] {
        #expect(remover.way(for: Find(path: path, isFolder: true)) == nil, "\(path)")
    }
    #expect(remover.way(for: Find(path: "/Users/me/www/app", isFolder: true)) == .trash)
    #expect(remover.way(for: Find(path: "/Users/me/Documents/old", isFolder: true)) == .trash)
}

@Test func packagesHoldingAGitProjectAreOnlyTrashed() async throws {
    let home = try Home()
    try home.file("www/node_modules/mine/.git/HEAD")
    let packages = try find("node_modules", in: await look(home.path + "/www"))
    #expect(packages.containsGit && Remover(home: home.path).way(for: packages) == .trash)
}

@Test func refusesSwappedFoldersAndLinkedParents() async throws {
    let home = try Home()
    try home.file("www/a/node_modules/x"); try home.file("other/node_modules/keep")
    let remover = Remover(home: home.path, trash: { _ in Issue.record("must not trash") })
    let seen = try find("node_modules", in: await look(home.path + "/www"))
    try FileManager.default.moveItem(atPath: home.path + "/www/a", toPath: home.path + "/moved")
    try home.link("www/a", to: "other")
    #expect(throws: Refusal.unsafeFolder) { try remover.remove(seen) }
    try FileManager.default.removeItem(atPath: home.path + "/www/a")
    try home.file("www/a/node_modules/new")
    #expect(throws: Refusal.changedSinceScan) { try remover.remove(seen) }
    #expect(home.has("other/node_modules/keep") && home.has("www/a/node_modules/new"))
}

@Test func resultsShrinkAfterRemoval() async throws {
    let home = try Home()
    try home.file("www/a/b/node_modules/x", String(repeating: "x", count: 100_000)); try home.file("www/a/keep")
    var survey = await look(home.path + "/www")
    let before = survey.root.bytes, gone = try find("node_modules", in: survey), a = try find("a", in: survey)
    survey.forget(gone)
    #expect(survey.root.bytes == before - gone.bytes)
    #expect(try find("a", in: survey).bytes == a.bytes - gone.bytes)
    #expect(survey.contents[gone.path] == nil && !survey.contents.values.joined().contains { $0.path == gone.path })
}
