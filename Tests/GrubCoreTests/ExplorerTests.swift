import Foundation
import Testing
@testable import GrubCore

@Test(arguments: ["top", "a/b/c/d"]) func surveysWithoutFollowingLinks(base: String) async throws {
    let home = try Home()
    let big = String(repeating: "x", count: 400_000)
    try home.file("outside/huge", String(repeating: "x", count: 4_000_000))
    try home.file("scan/\(base)/app/package.json"); try home.file("scan/\(base)/app/src/main", big)
    try home.file("scan/\(base)/app/node_modules/lib/index", big)
    try home.link("scan/\(base)/app/escape", to: "outside")
    let survey = await Explorer(minimum: 100_000).survey(home.path + "/scan")
    #expect(survey.root.bytes > 800_000 && survey.root.bytes < 1_200_000)
    let app = try #require(survey.contents["\(home.path)/scan/\(base)"]?.first)
    #expect(app.name == "app" && app.isProject && app.isFolder)
    #expect(app.rebuildable >= 400_000 && app.rebuildable < 600_000)
    #expect(survey.contents[app.path]?.map(\.name).sorted() == ["node_modules", "src"])
    #expect(app.changed != nil)
}
