import GrubCore
import SwiftUI

/// Renders the panel with sample data so its look can be checked without running a clean.
@MainActor public func renderSnapshots(to folder: URL) throws {
    func sample(_ id: String, _ items: [(String, Int64)]) -> (String, [Morsel]) {
        (id, items.map { Morsel(sample: $0.0, in: Place.all.first { $0.id == id }!, bytes: $0.1) })
    }
    let found = Dictionary(uniqueKeysWithValues: [
        sample("npm", [("content-v2", 6_900_000_000), ("index-v5", 480_000_000)]),
        sample("go", [("00", 1_400_000_000)]), sample("homebrew", [("downloads", 610_000_000)]),
        sample("xcode", [("Demo-abc", 2_100_000_000)]), sample("installers", [("Example-1.0.dmg", 293_000_000)]),
    ])
    let caches = Set(found.filter { $0.key != "installers" }.values.joined().map(\.id))
    let ready = Store(phase: .ready, found: found, chosen: caches); ready.expanded = ["npm"]
    let confirm = Store(phase: .ready, found: found, chosen: caches); confirm.permanent = true; confirm.confirming = true
    let burp = Store(phase: .done(9_800_000_000, .permanent, refused: 2), found: [:], chosen: []); burp.burping = true
    let stuffed = Store(phase: .looking, found: Dictionary(uniqueKeysWithValues: [sample("npm", [("content-v2", 32_000_000_000)])]), chosen: [])
    let states: [(String, Store, ColorScheme)] = [
        ("ready", ready, .light), ("confirm", confirm, .dark),
        ("eating", Store(phase: .eating, found: found, chosen: caches), .light),
        ("burp", burp, .dark),
        ("smug", Store(phase: .done(9_800_000_000, .trash, refused: 0), found: [:], chosen: []), .light),
        ("stuffed", stuffed, .dark),
        ("clean", Store(phase: .ready, found: [:], chosen: []), .light),
    ]
    let sheet = HStack(alignment: .top, spacing: 16) {
        ForEach(states, id: \.0) { _, store, scheme in
            var panel = Panel(store: store)
            let _ = panel.frozenTime = 1.1
            panel.background(scheme == .dark ? Color(white: 0.16) : Color(white: 0.96)).environment(\.colorScheme, scheme)
        }
        Image(nsImage: menuBarIcon).renderingMode(.template).resizable().frame(width: 72, height: 72).foregroundStyle(.black)
    }
    .padding(16).background(Color.gray)
    // A real (never shown) window, because ImageRenderer cannot draw native controls.
    let host = NSHostingView(rootView: sheet)
    host.frame = NSRect(origin: .zero, size: host.fittingSize)
    let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.5))
    guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { throw CocoaError(.fileWriteUnknown) }
    host.cacheDisplay(in: host.bounds, to: bitmap)
    guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
    try png.write(to: folder.appendingPathComponent("grub.png"))
}
