import AppKit
import GrubCore
import SwiftUI

func size(_ bytes: Int64) -> String { ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) }

public struct Panel: View {
    @Bindable var store: Store
    var frozenTime: Double?
    public init(store: Store) { self.store = store }

    public var body: some View {
        VStack(spacing: 12) {
            GrubView(mood: store.mood, fullness: store.fullness, frozenTime: frozenTime)
                .frame(height: 150)
            Text(headline).font(.system(.title2, design: .rounded, weight: .bold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            switch store.phase {
            case .looking, .eating: EmptyView()
            case .ready: if !store.places.isEmpty { list; feedControls }
            case .done(_, _, let refused):
                if refused > 0 { Text("\(refused) left alone because they were in use or had changed.").font(.callout).multilineTextAlignment(.center) }
                if case .done(1..., .trash, _) = store.phase {
                    Text("To free it, right-click the Trash in your Dock and choose Empty Trash.").multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                Button("Look again") { Task { await store.look() } }.controlSize(.large)
            }
            HStack {
                if store.phase == .ready { Button("Rescan") { Task { await store.look() } } }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }.disabled(store.phase == .eating)
            }
            .buttonStyle(.plain).foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(width: 320)
    }

    private var headline: String {
        switch store.phase {
        case .looking: "What do you want?"
        case .eating: "Mine. Don’t watch."
        case .ready: store.places.isEmpty ? "Ugh. Spotless. Disgusting." : "\(size(store.totalBytes)) of junk"
        case .done(0, _, _): "Hmph. Got nothing."
        case .done(let bytes, .trash, _): "\(size(bytes)) is in the Trash, still taking up space."
        case .done(let bytes, .permanent, _): "\(size(bytes)) gone. Fine. That was delicious."
        }
    }

    private var rows: some View {
        VStack(spacing: 2) { ForEach(store.places) { PlaceRow(place: $0, store: store) } }
    }

    @ViewBuilder private var list: some View {
        if frozenTime != nil { rows } else {
            ViewThatFits(in: .vertical) { rows; ScrollView { rows } }.frame(maxHeight: 340)
        }
    }

    private var feedControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("Delete now, skip the Trash", isOn: $store.permanent)
            Button { Task { await store.feed() } } label: {
                Text(store.confirming ? "Permanently delete \(size(store.menuBytes))?" : store.permanent ? "Delete \(size(store.menuBytes))" : "Move \(size(store.menuBytes)) to Trash")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
            .tint(store.confirming ? .red : Color(red: 0.47, green: 0.33, blue: 0.52))
            .disabled(store.menu.isEmpty)
        }
    }
}

private struct PlaceRow: View {
    let place: Place
    let store: Store

    var body: some View {
        let morsels = store.morsels(place), busy = store.isBusy(place), open = store.expanded.contains(place.id)
        let picked = morsels.filter { store.chosen.contains($0.id) }.count
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                Button { store.toggle(place) } label: {
                    Image(systemName: picked == 0 || busy ? "square" : picked == morsels.count ? "checkmark.square.fill" : "minus.square.fill")
                }
                .disabled(busy)
                .accessibilityLabel("\(place.name), \(picked) of \(morsels.count) selected")
                Button { store.expanded.formSymmetricDifference([place.id]) } label: {
                    HStack(spacing: 6) {
                        Text(place.name)
                        if busy { Text("open now").foregroundStyle(.secondary) }
                        Spacer()
                        Text(size(store.bytes(place))).monospacedDigit().foregroundStyle(.secondary)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                            .rotationEffect(.degrees(open ? 90 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .help("~/\(place.path)")
            }
            .frame(minHeight: 24)
            if open {
                ForEach(morsels) { morsel in
                    Button { store.toggle(morsel) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: store.chosen.contains(morsel.id) && !busy ? "checkmark.square.fill" : "square")
                            Text(morsel.name).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text(size(morsel.bytes)).monospacedDigit().foregroundStyle(.secondary)
                        }
                        .font(.callout).contentShape(Rectangle())
                    }
                    .disabled(busy).help("~/\(place.path)/\(morsel.name)").padding(.leading, 24)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

public struct GrubScene: Scene {
    @State private var store = Store()
    public init() {}
    public var body: some Scene {
        MenuBarExtra {
            Panel(store: store).task { if store.phase == .looking || store.phase == .ready { await store.look() } }
        } label: { Image(nsImage: menuBarIcon) }
        .menuBarExtraStyle(.window)
    }
}
