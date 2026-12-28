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
    let confirm = Store(phase: .ready, found: found, chosen: caches); confirm.toggle(Place.all.last!); confirm.confirming = true
    let burp = Store(phase: .done(9_800_000_000, refused: 2, binEmptied: true), found: [:], chosen: []); burp.burping = true
    let stuffed = Store(phase: .looking, found: Dictionary(uniqueKeysWithValues: [sample("npm", [("content-v2", 32_000_000_000)])]), chosen: [])
    let bin = Store(phase: .ready, found: found, chosen: caches)
    (bin.binNames, bin.binTicked, bin.binOpen) = (["holiday-notes.txt", "old-screenshot.png"], true, true)
    let emptied = Store(phase: .done(0, refused: 0, binEmptied: true), found: [:], chosen: [])
    let states: [(String, Store, ColorScheme)] = [
        ("ready", ready, .light), ("confirm", confirm, .dark),
        ("eating", Store(phase: .eating, found: found, chosen: caches), .light),
        ("burp", burp, .dark),
        ("smug", Store(phase: .done(9_800_000_000, refused: 0, binEmptied: false), found: [:], chosen: []), .light),
        ("stuffed", stuffed, .dark), ("bin", bin, .light), ("emptied", emptied, .dark),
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

/// Runs a real survey of a folder and draws the result.
@MainActor public func renderBig(_ folder: String, to output: URL) async throws {
    let finder = BigFinder(), began = Date()
    await finder.survey(folder)
    print("survey:", String(format: "%.1fs", Date().timeIntervalSince(began)), size(finder.total), "closed:", finder.closed)
    finder.asking = finder.rows.dropFirst().first?.path
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 640), styleMask: .borderless, backing: .buffered, defer: false)
    let host = NSHostingView(rootView: BigWindow(finder: finder).background(Color(white: 0.96)).environment(\.colorScheme, .light))
    window.contentView = host
    try await Task.sleep(for: .seconds(0.5))
    guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
    host.cacheDisplay(in: host.bounds, to: bitmap)
    try bitmap.representation(using: .png, properties: [:])?.write(to: output)
}

/// Sends real mouse clicks across one row and reports any spot that does not tick it.
@MainActor public func checkClicks() -> String {
    let place = Place.all[0], morsel = Morsel(sample: "content-v2", in: place, bytes: 1_000_000)
    let store = Store(phase: .ready, found: [place.id: [morsel]], chosen: [])
    let host = NSHostingView(rootView: PlaceRow(place: place, store: store).frame(width: 300))
    host.frame = NSRect(origin: .zero, size: host.fittingSize)
    let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.contentView = host
    window.setFrameOrigin(NSPoint(x: -5000, y: -5000))
    window.orderFrontRegardless()
    RunLoop.main.run(until: Date().addingTimeInterval(0.2))
    var tried = 0, missed: [String] = []
    for x in stride(from: 4.0, to: 260, by: 8) {
        for y in stride(from: 3.0, to: host.frame.height - 2, by: 5) {
            let before = store.chosen
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                window.sendEvent(NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.005))
            tried += 1
            if store.chosen == before { missed.append("\(Int(x)),\(Int(y))") }
        }
    }
    return "clicks: \(tried), missed: \(missed.count) \(missed.prefix(12))"
}
