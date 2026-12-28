import AppKit
import GrubCore
import Observation

@MainActor @Observable
public final class Store {
    enum Phase: Equatable { case looking, ready, eating, done(Int64, refused: Int) }

    enum BinState: Equatable { case closed, asking, showing([String]), emptying, note(String) }

    var phase = Phase.looking
    var bin = BinState.closed
    var found: [String: [Morsel]] = [:]
    var chosen: Set<String> = []
    var confirming = false
    var expanded: Set<String> = []
    /// Counts down to zero while he eats, so the heap shrinks at the real pace.
    var leftover: Int64?
    var burping = false
    /// What the user ticked or unticked, kept when the panel is reopened.
    private var decisions: [String: Bool] = [:]
    private var scanning = false
    private let cleaner: Cleaner

    public init() {
        cleaner = Cleaner(isRunning: { !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty })
    }

    /// Fixed data for previews and snapshots. Never touches the disk.
    init(phase: Phase, found: [String: [Morsel]], chosen: Set<String>) {
        cleaner = Cleaner(isRunning: { _ in true })
        (self.phase, self.found, self.chosen) = (phase, found, chosen)
    }

    var places: [Place] { Place.all.filter { !(found[$0.id] ?? []).isEmpty } }
    func morsels(_ place: Place) -> [Morsel] { found[place.id] ?? [] }
    func bytes(_ place: Place) -> Int64 { morsels(place).reduce(0) { $0 + $1.bytes } }
    func isBusy(_ place: Place) -> Bool { cleaner.ownerIsRunning(place) }
    var menu: [Morsel] { places.filter { !isBusy($0) }.flatMap(morsels).filter { chosen.contains($0.id) } }
    var menuBytes: Int64 { menu.reduce(0) { $0 + $1.bytes } }
    var installers: [Morsel] { menu.filter { !$0.place.selectedByDefault } }
    var totalBytes: Int64 { places.reduce(0) { $0 + bytes($1) } }

    /// Rises quickly for the first few gigabytes, full at about 30 GB.
    var fullness: Double { min(1, log2(1 + Double(leftover ?? totalBytes) / 1e9) / 5) }

    var mood: Mood {
        if bin == .emptying { return .chewing }
        return switch phase {
        case .eating: .chewing
        case .done: burping ? .burping : .smug
        case .looking: .idle
        case .ready: places.isEmpty ? .asleep : .idle
        }
    }

    func look() async {
        guard phase != .eating, !scanning, !burping, !binIsBusy else { return }
        scanning = true
        defer { scanning = false }
        phase = .looking
        leftover = nil
        confirming = false
        let cleaner = cleaner
        let results = await withTaskGroup(of: (String, [Morsel]).self) { group in
            for place in Place.all { group.addTask(priority: .utility) { (place.id, cleaner.scan(place)) } }
            var all: [String: [Morsel]] = [:]
            for await (id, morsels) in group { all[id] = morsels }
            return all
        }
        found = results
        chosen = Set(results.values.joined().filter { decisions[$0.id] ?? $0.place.selectedByDefault }.map(\.id))
        phase = .ready
    }

    func feed() async {
        guard phase == .ready, !menu.isEmpty else { return }
        if !installers.isEmpty && !confirming { confirming = true; return }
        let cleaner = cleaner, menu = menu
        phase = .eating
        leftover = totalBytes
        var meal = Meal()
        for morsel in menu {
            let bite = await Task.detached(priority: .userInitiated) { cleaner.eat([morsel]) }.value
            meal.eaten += bite.eaten
            meal.refused += bite.refused
            leftover = (leftover ?? 0) - bite.bytes
        }
        confirming = false
        found = [:]
        phase = .done(meal.bytes, refused: meal.refused.count)
        guard !meal.eaten.isEmpty else { return }
        burping = true
        try? await Task.sleep(for: .seconds(2.5))
        burping = false
    }

    var binIsBusy: Bool {
        switch bin { case .asking, .showing, .emptying: true; case .closed, .note: false }
    }

    func openBin() async {
        guard !binIsBusy, phase != .eating else { return }
        bin = .asking
        do {
            let names = try await Bin.names()
            bin = names.isEmpty ? .note("The Trash is already empty.") : .showing(names)
        } catch { bin = .note(explain(error)) }
    }

    func emptyBin() async {
        guard case .showing(let seen) = bin else { return }
        bin = .emptying
        do {
            // If something new landed in the Trash, show it before deleting it.
            let current = try await Bin.names()
            guard current == seen else { bin = current.isEmpty ? .note("The Trash is already empty.") : .showing(current); return }
            try await Bin.empty()
            let left = try await Bin.names().count
            bin = .note(left == 0 ? "Trash emptied. Fine. That was delicious." : "Finder left \(left) items in the Trash.")
        } catch { bin = .note(explain(error)) }
    }

    private func explain(_ error: Error) -> String {
        switch error as? Bin.Problem {
        case .notAllowed: "Turn on Finder for Grub in System Settings, under Privacy & Security, Automation."
        case .cancelled: "Cancelled. Check the Trash to see what is left."
        case .failed(let code): "Finder could not do that (error \(code))."
        case nil: "Finder could not do that."
        }
    }

    func toggle(_ place: Place) { set(morsels(place), to: !morsels(place).allSatisfy { chosen.contains($0.id) }) }
    func toggle(_ morsel: Morsel) { set([morsel], to: !chosen.contains(morsel.id)) }

    private func set(_ morsels: [Morsel], to ticked: Bool) {
        confirming = false
        for morsel in morsels {
            decisions[morsel.id] = ticked
            if ticked { chosen.insert(morsel.id) } else { chosen.remove(morsel.id) }
        }
    }
}
