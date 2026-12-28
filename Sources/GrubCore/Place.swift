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

    /// These were put there by the user, so eating them takes a second click.
    public var needsSecondClick: Bool { rule != .cache }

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
        Place(id: "uv", name: "uv", path: ".cache/uv"),
        Place(id: "pre-commit", name: "pre-commit", path: ".cache/pre-commit"),
        Place(id: "cocoapods", name: "CocoaPods", path: "Library/Caches/CocoaPods"),
        Place(id: "swiftpm", name: "Swift packages", path: "Library/Caches/org.swift.swiftpm"),
        Place(id: "golangci", name: "golangci-lint", path: "Library/Caches/golangci-lint"),
        Place(id: "firefox", name: "Firefox cache", path: "Library/Caches/Firefox",
              ownerBundleID: "org.mozilla.firefox"),
        Place(id: "slack", name: "Slack cache", path: "Library/Application Support/Slack/Cache",
              ownerBundleID: "com.tinyspeck.slackmacgap"),
        Place(id: "linear", name: "Linear cache", path: "Library/Application Support/Linear/Cache",
              ownerBundleID: "com.linear"),
        Place(id: "linear-code", name: "Linear code cache", path: "Library/Application Support/Linear/Code Cache",
              ownerBundleID: "com.linear"),
        Place(id: "discord", name: "Discord cache", path: "Library/Application Support/discord/Cache",
              ownerBundleID: "com.hnc.Discord"),
        // Bigger downloads, or things a running tool may need, so the user ticks these.
        Place(id: "npx", name: "npx tools", path: ".npm/_npx", selectedByDefault: false),
        Place(id: "playwright", name: "Playwright browsers", path: "Library/Caches/ms-playwright", selectedByDefault: false),
        Place(id: "gradle", name: "Gradle versions", path: ".gradle/wrapper/dists", selectedByDefault: false),
        Place(id: "pulumi", name: "Pulumi plugins", path: ".pulumi/plugins", selectedByDefault: false),
        Place(id: "minikube", name: "minikube images", path: ".minikube/cache", selectedByDefault: false),
        Place(id: "device-support", name: "Xcode device support", path: "Library/Developer/Xcode/iOS DeviceSupport",
              ownerBundleID: "com.apple.dt.Xcode", selectedByDefault: false),
        Place(id: "installers", name: "Old installers", path: "Downloads",
              rule: .installers(minimumAgeDays: 14), selectedByDefault: false),
    ]
}
