import AppKit
import GrubCore
import Observation

@MainActor @Observable
public final class Store {
    enum Phase: Equatable { case looking, ready, eating, done(Int64, refused: Int, binEmptied: Bool) }

    var phase = Phase.looking
    /// What Finder said is in the Trash. Only asked for when the user ticks or opens that row.
    var binNames: [String]?
    var binTicked = false
    var binOpen = false
    var binAsking = false
    /// Said once, for example when Finder is not allowed or the Trash was empty.
    var binNote: String?
    var found: [String: [Morsel]] = [:]
    var chosen: Set<String> = []
    var confirming = false
    var expanded: Set<String> = []
    /// Counts down to zero while he eats, so the heap shrinks at the real pace.
    var leftover: Int64?
    var burping = false
    /// What the user ticked or unticked, kept when the panel is reopened.
    private var decisions: [String: Bool] = [:]
    private(set) var scanning = false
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
    var installers: [Morsel] { menu.filter(\.place.needsSecondClick) }
    var totalBytes: Int64 { places.reduce(0) { $0 + bytes($1) } }

    /// Rises quickly for the first few gigabytes, full at about 30 GB.
    var fullness: Double { min(1, log2(1 + Double(leftover ?? totalBytes) / 1e9) / 5) }

    var mood: Mood {
        switch phase {
        case .eating: .chewing
        case .done: burping ? .burping : .smug
        case .looking: .idle
        case .ready: places.isEmpty ? .asleep : .idle
        }
    }

    func look() async {
        guard phase != .eating, !scanning, !burping else { return }
        scanning = true
        defer { scanning = false }
        // Keep showing the last result while looking again, so the panel never blanks.
        confirming = false
        let cleaner = cleaner
        let results = await withTaskGroup(of: (String, [Morsel]).self) { group in
            for place in Place.all { group.addTask(priority: .utility) { (place.id, cleaner.scan(place)) } }
            var all: [String: [Morsel]] = [:]
            for await (id, morsels) in group { all[id] = morsels }
            return all
        }
        guard phase != .eating else { return }
        leftover = nil
        if !binAsking { (binTicked, binOpen, binNames) = (false, false, nil) }
        if case .done = phase { binNote = nil }
        found = results
        chosen = Set(results.values.joined().filter { decisions[$0.id] ?? $0.place.selectedByDefault }.map(\.id))
        phase = .ready
    }

    var nothingPicked: Bool { menu.isEmpty && !binTicked }
    /// Things the user put there themselves, so deleting them takes a second click.
    var personal: Int { installers.count + (binTicked ? binNames?.count ?? 0 : 0) }

    func feed() async {
        guard phase == .ready, !nothingPicked, !binAsking else { return }
        if personal > 0 && !confirming { confirming = true; return }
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
        let binEmptied = binTicked ? await emptyBin() : false
        found = [:]
        phase = .done(meal.bytes, refused: meal.refused.count, binEmptied: binEmptied)
        guard !meal.eaten.isEmpty || binEmptied else { return }
        burping = true
        try? await Task.sleep(for: .seconds(2.5))
        burping = false
    }

    func toggleBin() async {
        confirming = false
        if binTicked { binTicked = false; return }
        guard await askBin() else { return }
        (binTicked, binOpen) = (true, true)
    }

    func openBin() async {
        if binOpen { binOpen = false } else if await askBin() { binOpen = true }
    }

    /// Returns true when there is something in the Trash.
    private func askBin() async -> Bool {
        guard !binAsking, phase == .ready else { return false }
        binAsking = true
        defer { binAsking = false }
        do {
            let names = try await Bin.names()
            (binNames, binNote) = (names, names.isEmpty ? "The Trash is already empty." : nil)
            return !names.isEmpty
        } catch {
            (binNames, binNote) = (nil, explain(error))
            return false
        }
    }

    private func emptyBin() async -> Bool {
        let seen = binNames
        (binTicked, binOpen, binNames, binNote) = (false, false, nil, nil)
        do {
            // Never delete something the user was not shown.
            guard try await Bin.names() == seen else {
                binNote = "The Trash changed after you looked, so I left it. Rescan and tick it again."
                return false
            }
            try await Bin.empty()
            let left = try await Bin.names().count
            if left > 0 { binNote = "Finder left \(left) items in the Trash." }
            return left == 0
        } catch {
            binNote = explain(error)
            return false
        }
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
