import AppKit
import GrubCore
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

private let night = Color(red: 0.16, green: 0.11, blue: 0.20)
private let floor = Color(red: 0.25, green: 0.17, blue: 0.30)
private let bone = Color(red: 0.97, green: 0.93, blue: 0.82)
private let moss = Color(red: 0.62, green: 0.71, blue: 0.33)

/// Draws every picture in the README, from sample data only.
@MainActor public func renderReadme(to folder: URL) async throws {
    try write(ImageRenderer(content: Banner()), to: folder.appendingPathComponent("banner.png"))
    try write(ImageRenderer(content: Moods()), to: folder.appendingPathComponent("moods.png"))
    try renderMeal(to: folder.appendingPathComponent("meal.gif"))

    func sample(_ id: String, _ items: [(String, Int64)]) -> (String, [Morsel]) {
        (id, items.map { Morsel(sample: $0.0, in: Place.all.first { $0.id == id }!, bytes: $0.1) })
    }
    let found = Dictionary(uniqueKeysWithValues: [
        sample("npm", [("content-v2", 6_900_000_000)]), sample("go", [("00", 1_400_000_000)]),
        sample("homebrew", [("downloads", 610_000_000)]), sample("uv", [("wheels-v6", 925_000_000)]),
        sample("playwright", [("chromium-1208", 2_100_000_000)]),
    ])
    let panel = Panel(store: Store(phase: .ready, found: found, chosen: Set(found.filter { $0.key != "playwright" }.values.joined().map(\.id))))
    try await shoot(panel, NSSize(width: 340, height: 580), to: folder.appendingPathComponent("panel.png"))

    // Inside the home folder so the rows look as they do in use. Only the last part is ever shown.
    let base = NSHomeDirectory() + "/projects"
    func project(_ name: String, _ bytes: Int64, packages: Int64, months: Double = 0) -> Find {
        var find = Find(path: "\(base)/\(name)", bytes: bytes, changed: Date().addingTimeInterval(-months * 30.5 * 86_400), isFolder: true)
        (find.rebuildable, find.isProject) = (packages, true)
        return find
    }
    let kids = [project("space-invoices", 9_400_000_000, packages: 700_000_000), project("cat-weather", 4_100_000_000, packages: 3_900_000_000),
                project("todo-app-final-v7", 2_600_000_000, packages: 2_500_000_000, months: 14), project("portfolio", 1_300_000_000, packages: 1_200_000_000, months: 7),
                project("synth-toy", 800_000_000, packages: 640_000_000), project("bread-tracker", 420_000_000, packages: 390_000_000, months: 5)]
    let root = Find(path: base, bytes: kids.reduce(0) { $0 + $1.bytes }, isFolder: true)
    try await shoot(BigWindow(finder: BigFinder(sample: Survey(sample: root, contents: kids))), NSSize(width: 560, height: 580), to: folder.appendingPathComponent("big.png"))
}

private struct Banner: View {
    var body: some View {
        ZStack(alignment: .bottom) {
            night
            floor.frame(height: 74)
            HStack(alignment: .bottom, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Grub").font(.system(size: 170, weight: .black, design: .rounded)).foregroundStyle(bone)
                    Text("eats your Mac’s junk.").font(.system(size: 44, weight: .bold, design: .rounded)).foregroundStyle(moss)
                }
                .padding(.leading, 70).padding(.bottom, 130)
                Spacer(minLength: 0)
            }
            GrubView(mood: .idle, fullness: 1, frozenTime: 1.1).frame(width: 760, height: 390).offset(x: 285, y: -14)
            Text("What do you want?").font(.system(size: 28, weight: .bold, design: .rounded)).foregroundStyle(night)
                .padding(.horizontal, 24).padding(.vertical, 14)
                .background(bone, in: UnevenRoundedRectangle(topLeadingRadius: 24, bottomLeadingRadius: 24, bottomTrailingRadius: 4, topTrailingRadius: 24))
                .rotationEffect(.degrees(-4)).offset(x: 90, y: -400)
        }
        .frame(width: 1280, height: 520).clipped()
    }
}

private struct Moods: View {
    private let moods: [(Mood, Double, String)] = [
        (.idle, 0.9, "Hungry"), (.chewing, 0.5, "Busy"), (.burping, 0.1, "Pardon"), (.smug, 0, "Smug"), (.asleep, 0, "Bored"),
    ]
    var body: some View {
        HStack(spacing: 0) {
            ForEach(moods, id: \.2) { mood, fullness, name in
                VStack(spacing: 14) {
                    GrubView(mood: mood, fullness: fullness, frozenTime: 1.1).frame(width: 256, height: 132)
                    Text(name).font(.system(size: 24, weight: .bold, design: .rounded)).foregroundStyle(bone)
                }
            }
        }
        .padding(.vertical, 30).frame(width: 1280).background(night)
    }
}

private struct MealFrame: View {
    let time: Double
    var body: some View {
        let (mood, fullness, line): (Mood, Double, String) = switch time {
        case ..<1: (.idle, 1, "What do you want?")
        case ..<4: (.chewing, 1 - (time - 1) / 3, "Mine. Don’t watch.")
        case ..<5.2: (.burping, 0, "Burp.")
        default: (.smug, 0, "Fine. That was delicious.")
        }
        ZStack(alignment: .bottom) {
            night
            floor.frame(height: 46)
            GrubView(mood: mood, fullness: fullness, frozenTime: time + 0.5).frame(width: 640, height: 250).offset(y: -8)
            Text(line).font(.system(size: 28, weight: .bold, design: .rounded)).foregroundStyle(bone).offset(y: -290)
        }
        .frame(width: 640, height: 350)
    }
}

@MainActor private func renderMeal(to url: URL) throws {
    let rate = 12.0, frames = Int(7 * rate)
    guard let file = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, frames, nil) else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationSetProperties(file, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
    for i in 0..<frames {
        guard let image = ImageRenderer(content: MealFrame(time: Double(i) / rate)).cgImage else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(file, image, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 1 / rate]] as CFDictionary)
    }
    guard CGImageDestinationFinalize(file) else { throw CocoaError(.fileWriteUnknown) }
}

@MainActor private func write<V: View>(_ renderer: ImageRenderer<V>, to url: URL) throws {
    guard let image = renderer.cgImage, let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
    try png.write(to: url)
}

@MainActor private func shoot(_ view: some View, _ size: NSSize, to url: URL) async throws {
    let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
    let host = NSHostingView(rootView: view.background(Color(white: 0.96)).environment(\.colorScheme, .light))
    window.contentView = host
    try await Task.sleep(for: .seconds(0.4))
    guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * 2, pixelsHigh: Int(size.height) * 2, bitsPerSample: 8, samplesPerPixel: 4,
                                        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { throw CocoaError(.fileWriteUnknown) }
    bitmap.size = size
    host.cacheDisplay(in: host.bounds, to: bitmap)
    try bitmap.representation(using: .png, properties: [:])?.write(to: url)
}
