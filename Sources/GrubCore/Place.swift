import Foundation

/// A location Grub may eat from. The initializer is internal on purpose:
/// the app can only use the places listed here, never a path from elsewhere.
/// Keep this list in step with Support/Grub.entitlements.
public struct Place: Identifiable, Sendable, Hashable {
    enum Rule: Sendable, Hashable {
        /// Everything directly inside the folder is rebuildable cache.
        case cache
        /// Only .dmg and .pkg files at least this many days old.
        case installers(minimumAgeDays: Int)
    }

    public let id: String
    public let name: String
    /// Path relative to the home folder.
    public let path: String
    let rule: Rule
    /// Skipped while this app is open.
    public let ownerBundleID: String?
    public let selectedByDefault: Bool

    init(id: String, name: String, path: String, rule: Rule = .cache,
         ownerBundleID: String? = nil, selectedByDefault: Bool = true) {
        self.id = id
        self.name = name
        self.path = path
        self.rule = rule
        self.ownerBundleID = ownerBundleID
        self.selectedByDefault = selectedByDefault
    }

    public static let all: [Place] = [
        Place(id: "npm", name: "npm", path: ".npm/_cacache"),
        Place(id: "pnpm", name: "pnpm", path: "Library/Caches/pnpm"),
        Place(id: "yarn", name: "Yarn", path: "Library/Caches/Yarn"),
        Place(id: "node-gyp", name: "node-gyp", path: "Library/Caches/node-gyp"),
        Place(id: "go", name: "Go builds", path: "Library/Caches/go-build"),
        Place(id: "pip", name: "pip", path: "Library/Caches/pip"),
        Place(id: "homebrew", name: "Homebrew", path: "Library/Caches/Homebrew"),
        Place(id: "xcode", name: "Xcode builds", path: "Library/Developer/Xcode/DerivedData",
              ownerBundleID: "com.apple.dt.Xcode"),
        Place(id: "chrome", name: "Chrome cache", path: "Library/Caches/Google/Chrome",
              ownerBundleID: "com.google.Chrome"),
        Place(id: "installers", name: "Old installers", path: "Downloads",
              rule: .installers(minimumAgeDays: 14), selectedByDefault: false),
    ]
}
