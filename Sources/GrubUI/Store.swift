import AppKit
import GrubCore
import Observation

@MainActor @Observable
public final class Store {
    enum Phase: Equatable { case looking, ready, eating, done(Int64, Disposal, refused: Int) }

    var phase = Phase.looking
    var found: [String: [Morsel]] = [:]
    var chosen: Set<String> = []
    var permanent = false { didSet { confirming = false } }
    var confirming = false
    var expanded: Set<String> = []
    /// Counts down to zero while he eats, so the heap shrinks at the real pace.
    var leftover: Int64?
    var burping = false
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
        guard phase != .eating else { return }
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
        chosen = Set(Place.all.filter(\.selectedByDefault).flatMap { results[$0.id] ?? [] }.map(\.id))
        phase = .ready
    }

    func feed() async {
        guard phase == .ready, !menu.isEmpty else { return }
        if permanent && !confirming { confirming = true; return }
        let cleaner = cleaner, menu = menu, disposal: Disposal = permanent ? .permanent : .trash
        phase = .eating
        leftover = totalBytes
        var meal = Meal()
        for morsel in menu {
            let bite = await Task.detached(priority: .userInitiated) { cleaner.eat([morsel], disposal: disposal) }.value
            meal.eaten += bite.eaten
            meal.refused += bite.refused
            leftover = (leftover ?? 0) - bite.bytes
        }
        permanent = false
        found = [:]
        phase = .done(meal.bytes, disposal, refused: meal.refused.count)
        guard !meal.eaten.isEmpty else { return }
        burping = true
        try? await Task.sleep(for: .seconds(2.5))
        burping = false
    }

    func toggle(_ place: Place) {
        let ids = morsels(place).map(\.id)
        confirming = false
        if ids.allSatisfy(chosen.contains) { chosen.subtract(ids) } else { chosen.formUnion(ids) }
    }
    func toggle(_ morsel: Morsel) {
        confirming = false
        chosen.formSymmetricDifference([morsel.id])
    }
}
