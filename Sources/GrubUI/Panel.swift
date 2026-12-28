import AppKit
import GrubCore
import SwiftUI

func size(_ bytes: Int64) -> String { ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) }

let plum = Color(red: 0.47, green: 0.33, blue: 0.52)

public struct Panel: View {
    let store: Store
    var frozenTime: Double?
    @Environment(\.openWindow) private var openWindow
    public init(store: Store) { self.store = store }

    public var body: some View {
        VStack(spacing: 0) {
            GrubView(mood: store.mood, fullness: store.fullness, frozenTime: frozenTime)
                .frame(height: 156)
                .padding(.top, 14)
                .background(alignment: .bottom) { plum.opacity(0.22).frame(height: 22) }
                .background(plum.opacity(0.12))
            VStack(spacing: 14) {
                switch store.bin {
                case .asking: quip("Asking Finder…")
                case .emptying: quip("Mine. Don’t watch.")
                case .showing(let names): binContents(names)
                case .closed, .note: junk
                }
                HStack(spacing: 2) {
                    if store.phase != .looking && store.phase != .eating && !store.binIsBusy {
                        Button("What’s big?") { NSApp.activate(); openWindow(id: "big") }
                        Button("Empty Trash…") { Task { await store.openBin() } }.disabled(store.burping)
                        Button("Rescan") { Task { await store.look() } }.disabled(store.burping)
                    }
                    Spacer()
                    Button("Quit") { NSApp.terminate(nil) }.disabled(store.phase == .eating || store.bin == .emptying)
                }
                .buttonStyle(QuietButton())
            }
            .padding(16)
        }
        .frame(width: 340)
    }

    @ViewBuilder private var junk: some View {
        headline
        switch store.phase {
        case .looking, .eating: EmptyView()
        case .ready:
            if !store.places.isEmpty {
                list
                Button(eatLabel) { Task { await store.feed() } }
                    .buttonStyle(BigButton(color: store.confirming ? Color(red: 0.72, green: 0.22, blue: 0.20) : plum))
                    .disabled(store.menu.isEmpty)
            }
        case .done(_, let refused):
            if refused > 0 {
                Text("\(refused) left alone because they were in use or had changed.")
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
        }
        if case .note(let text) = store.bin {
            Text(text).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private func binContents(_ names: [String]) -> some View {
        let list = VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(names.enumerated()), id: \.offset) { Text($0.element).lineLimit(1).truncationMode(.middle).help($0.element) }
        }
        .font(.callout).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8)
        quip(names.count == 1 ? "1 thing in the Trash" : "\(names.count) things in the Trash")
        if frozenTime != nil { list } else { ViewThatFits(in: .vertical) { list; ScrollView { list } }.frame(maxHeight: 240) }
        Button("Delete them for good") { Task { await store.emptyBin() } }
            .buttonStyle(BigButton(color: Color(red: 0.72, green: 0.22, blue: 0.20)))
        Button("Keep them") { store.bin = .closed }.buttonStyle(QuietButton())
    }

    private var eatLabel: String {
        if store.menu.isEmpty { return "Pick something" }
        if store.confirming { return "Really delete \(store.installers.count == 1 ? "the installer" : "\(store.installers.count) installers") too?" }
        return "Delete \(size(store.menuBytes))"
    }

    @ViewBuilder private var headline: some View {
        switch store.phase {
        case .looking: quip("What do you want?")
        case .eating: quip("Mine. Don’t watch.")
        case .ready where store.places.isEmpty: quip("Ugh. Spotless. Disgusting.")
        case .ready: figure(store.totalBytes, "of junk")
        case .done(0, _): quip("Hmph. Got nothing.")
        case .done(let bytes, _):
            VStack(spacing: 4) { figure(bytes, "freed"); quip("Fine. That was delicious.") }
        }
    }
    private func quip(_ text: String) -> some View { Text(text).font(.system(.title3, design: .rounded, weight: .semibold)) }
    private func figure(_ bytes: Int64, _ word: String) -> some View {
        Text("\(Text(size(bytes)).font(.system(size: 32, weight: .bold, design: .rounded))) \(Text(word).font(.system(.title3, design: .rounded, weight: .semibold)))")
            .monospacedDigit()
    }

    private var rows: some View {
        VStack(spacing: 0) { ForEach(store.places) { PlaceRow(place: $0, store: store) } }
    }
    @ViewBuilder private var list: some View {
        if frozenTime != nil { rows } else {
            ViewThatFits(in: .vertical) { rows; ScrollView { rows } }.frame(maxHeight: 340)
        }
    }
}

struct PlaceRow: View {
    let place: Place
    let store: Store

    var body: some View {
        let morsels = store.morsels(place), busy = store.isBusy(place), open = store.expanded.contains(place.id)
        let picked = morsels.filter { store.chosen.contains($0.id) }.count
        let tick: Tick.State = busy || picked == 0 ? .off : picked == morsels.count ? .on : .some
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Button { store.toggle(place) } label: {
                    HStack(spacing: 10) {
                        Tick(state: tick)
                        Text(place.name).fontWeight(.medium)
                        if busy { Text("open now").foregroundStyle(.secondary) }
                        Spacer(minLength: 8)
                        Text(size(store.bytes(place))).monospacedDigit()
                    }
                }
                .buttonStyle(RowButton(height: 34)).disabled(busy)
                .accessibilityValue("\(picked) of \(morsels.count) selected")
                Button { store.expanded.formSymmetricDifference([place.id]) } label: {
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        .rotationEffect(.degrees(open ? 90 : 0)).frame(width: 14)
                }
                .buttonStyle(RowButton(height: 34)).fixedSize()
                .accessibilityLabel(open ? "Hide \(place.name) items" : "Show \(place.name) items")
            }
            .help("~/\(place.path)")
            if open {
                ForEach(morsels) { morsel in
                    Button { store.toggle(morsel) } label: {
                        HStack(spacing: 10) {
                            Tick(state: store.chosen.contains(morsel.id) && !busy ? .on : .off)
                            Text(morsel.name).lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 8)
                            Text(size(morsel.bytes)).monospacedDigit().foregroundStyle(.secondary)
                        }
                        .font(.callout)
                    }
                    .buttonStyle(RowButton(height: 28)).disabled(busy)
                    .help("~/\(place.path)/\(morsel.name)")
                    .padding(.leading, 26).padding(.trailing, 30)
                }
            }
        }
    }
}

private struct Tick: View {
    enum State { case off, some, on }
    let state: State
    var body: some View {
        RoundedRectangle(cornerRadius: 5)
            .fill(state == .off ? Color.primary.opacity(0.06) : plum)
            .strokeBorder(state == .off ? Color.primary.opacity(0.35) : .clear, lineWidth: 1.5)
            .overlay {
                if state != .off {
                    Image(systemName: state == .on ? "checkmark" : "minus").font(.system(size: 10, weight: .heavy)).foregroundStyle(.white)
                }
            }
            .frame(width: 18, height: 18)
    }
}

/// The whole rectangle is clickable, not only the parts with ink on them.
private struct RowButton: ButtonStyle {
    let height: Double
    func makeBody(configuration: Configuration) -> some View { Row(configuration: configuration, height: height) }
    private struct Row: View {
        let configuration: Configuration, height: Double
        @State private var hovering = false
        @Environment(\.isEnabled) private var enabled
        var body: some View {
            configuration.label
                .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: height)
                .background(Color.primary.opacity(!enabled ? 0 : configuration.isPressed ? 0.12 : hovering ? 0.06 : 0), in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
                .opacity(enabled ? 1 : 0.5)
                .onHover { hovering = $0 }
        }
    }
}

struct BigButton: ButtonStyle {
    let color: Color
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.title3, design: .rounded, weight: .bold)).monospacedDigit().foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(color.opacity(configuration.isPressed ? 0.8 : 1), in: RoundedRectangle(cornerRadius: 11))
            .contentShape(Rectangle())
            .opacity(enabled ? 1 : 0.45)
    }
}

struct QuietButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.lineLimit(1).fixedSize().foregroundStyle(.secondary)
            .padding(.horizontal, 8).frame(minHeight: 26).contentShape(Rectangle())
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.6 : 1)
    }
}

public struct GrubScene: Scene {
    @State private var store = Store()
    @State private var finder = BigFinder()
    public init() {}
    public var body: some Scene {
        MenuBarExtra {
            Panel(store: store)
                .task { await store.look() }
                // Look afresh each time the panel opens.
                .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { note in
                    guard (note.object as? NSWindow)?.title != BigWindow.title else { return }
                    Task { await store.look() }
                }
        } label: { Image(nsImage: menuBarIcon) }
        .menuBarExtraStyle(.window)
        Window(BigWindow.title, id: "big") { BigWindow(finder: finder) }
            .defaultSize(width: 560, height: 640)
    }
}
