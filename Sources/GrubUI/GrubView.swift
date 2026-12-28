import SwiftUI

public enum Mood: Sendable { case idle, chewing, burping, smug, asleep }

/// Grub: a squat, shaggy plum blob with mossy tufts, odd eyes, one snaggletooth
/// and a bad attitude, who lives in a heap of old computer junk.
struct GrubView: View {
    let mood: Mood
    /// 0 is a clean Mac, 1 is a very full one. Sets his girth and the size of his heap.
    let fullness: Double
    var frozenTime: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || frozenTime != nil)) { timeline in
            let time = frozenTime ?? (reduceMotion ? 1 : timeline.date.timeIntervalSinceReferenceDate)
            Canvas { context, size in
                Drawing(mood: mood, fullness: fullness, time: time).draw(in: &context, size: size)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Grub")
    }
}

private struct Drawing {
    let mood: Mood, fullness: Double, time: Double
    let plum = Color(red: 0.47, green: 0.33, blue: 0.52)
    let shade = Color(red: 0.36, green: 0.24, blue: 0.41)
    let belly = Color(red: 0.60, green: 0.46, blue: 0.62)
    let moss = Color(red: 0.50, green: 0.58, blue: 0.27)
    let ink = Color(red: 0.17, green: 0.10, blue: 0.20)
    let bone = Color(red: 0.97, green: 0.93, blue: 0.82)
    let rust = Color(red: 0.76, green: 0.42, blue: 0.27)
    let slate = Color(red: 0.33, green: 0.42, blue: 0.50)

    private func oval(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h))
    }
    /// Steady pseudo-random value from 0 to 1, so the fur does not shimmer.
    private func noise(_ i: Int) -> Double {
        let v = sin(Double(i) * 12.9898) * 43758.5453
        return v - v.rounded(.down)
    }

    func draw(in c: inout GraphicsContext, size: CGSize) {
        let s = size.height / 160
        c.translateBy(x: size.width / 2, y: size.height - 8 * s)
        c.scaleBy(x: s, y: s)

        let speed = mood == .chewing ? 11.0 : mood == .asleep ? 1.3 : 2.2
        let breath = sin(time * speed) * (mood == .chewing ? 0.035 : 0.015)
        let w = (108 + 44 * fullness) * (1 + breath), h = 108 * (1 - breath)

        heap(&c, front: false)
        for side in [-1.0, 1] { c.fill(oval(side * w * 0.24, -3, 36, 15), with: .color(ink)) }
        tufts(&c, w: w, h: h)
        coat(&c, w: w, h: h)
        eyes(&c, h: h)
        mouth(&c, h: h)
        heap(&c, front: true)
    }

    // MARK: Body

    /// A point on his outline. Heavier at the bottom than the top.
    private func outline(_ angle: Double, _ w: Double, _ h: Double, _ scale: Double = 1) -> CGPoint {
        let y = sin(angle), sag = 1 + 0.16 * y
        return CGPoint(x: cos(angle) * w / 2 * sag * scale, y: -h / 2 + y * h / 2 * scale)
    }

    private func tufts(_ c: inout GraphicsContext, w: Double, h: Double) {
        for (i, x) in [-0.22, -0.09, 0.05, 0.19].enumerated() {
            let sway = sin(time * 1.6 + Double(i)) * 2, tall = [13.0, 24, 18, 11][i]
            let base = CGPoint(x: x * w, y: -h * 0.93)
            var tuft = Path()
            tuft.move(to: CGPoint(x: base.x - 8, y: base.y + 10))
            tuft.addQuadCurve(to: CGPoint(x: base.x + sway + x * 34, y: base.y - tall), control: CGPoint(x: base.x - 8, y: base.y - tall * 0.5))
            tuft.addQuadCurve(to: CGPoint(x: base.x + 8, y: base.y + 10), control: CGPoint(x: base.x + 10, y: base.y - tall * 0.3))
            c.fill(tuft, with: .color(moss))
        }
    }

    private func coat(_ c: inout GraphicsContext, w: Double, h: Double) {
        // Ragged locks all the way round, each drooping towards the floor
        let locks = 40
        var fur = Path()
        fur.move(to: outline(0, w, h))
        for i in 0..<locks {
            let a = Double(i) / Double(locks) * 2 * .pi, b = Double(i + 1) / Double(locks) * 2 * .pi
            let tip = outline((a + b) / 2, w, h, 1.07 + noise(i) * 0.10), end = outline(b, w, h)
            let droop = 3 + noise(i + 50) * 4 + sin(time * 1.8 + Double(i)) * 0.6
            fur.addLine(to: CGPoint(x: tip.x, y: min(tip.y + droop, 1)))
            fur.addLine(to: CGPoint(x: end.x, y: min(end.y, 0)))
        }
        fur.closeSubpath()
        c.fill(fur, with: .color(plum))
        c.stroke(fur, with: .color(plum), style: StrokeStyle(lineWidth: 2, lineJoin: .round))

        c.fill(oval(0, -h * 0.17, w * 0.56, h * 0.30), with: .color(belly))
        // Loose strands
        for (i, p) in [(-0.38, 0.46), (-0.31, 0.30), (-0.41, 0.26), (0.37, 0.44), (0.30, 0.28), (0.41, 0.24), (-0.08, 0.13), (0.09, 0.17), (0.0, 0.24), (-0.30, 0.62), (0.31, 0.63)].enumerated() {
            let x = p.0 * w, y = -h * p.1, lean = p.0 * 9
            var strand = Path()
            strand.move(to: CGPoint(x: x - 4, y: y - 4))
            strand.addQuadCurve(to: CGPoint(x: x + lean, y: y + 6 + noise(i) * 3), control: CGPoint(x: x - 3, y: y + 3))
            strand.addLine(to: CGPoint(x: x + 5, y: y - 3))
            c.stroke(strand, with: .color(shade), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        // Things he has not noticed yet
        c.fill(oval(w * 0.41, -h * 0.55, 13, 9), with: .color(moss))
        c.fill(oval(w * 0.35, -h * 0.51, 7, 5), with: .color(moss))
        for (x, y) in [(-0.12, 0.27), (0.10, 0.29), (0.17, 0.22)] { c.fill(oval(w * x, -h * y, 4, 3), with: .color(bone)) }
        c.drawLayer { l in
            l.translateBy(x: -w * 0.36, y: -h * 0.50)
            l.rotate(by: .degrees(-38))
            var fish = Path()
            fish.move(to: CGPoint(x: -11, y: 0)); fish.addLine(to: CGPoint(x: 9, y: 0))
            for x in [-5.0, 0, 5] { fish.move(to: CGPoint(x: x - 1.5, y: -5)); fish.addLine(to: CGPoint(x: x + 1.5, y: 5)) }
            fish.move(to: CGPoint(x: -16, y: -5)); fish.addLine(to: CGPoint(x: -11, y: 0)); fish.addLine(to: CGPoint(x: -16, y: 5))
            l.stroke(fish, with: .color(bone), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            var head = Path()
            head.move(to: CGPoint(x: 8, y: -5)); head.addLine(to: CGPoint(x: 17, y: 0)); head.addLine(to: CGPoint(x: 8, y: 5)); head.closeSubpath()
            l.fill(head, with: .color(bone))
            l.fill(oval(11, -1, 2, 2), with: .color(ink))
        }
    }

    // MARK: Face

    private func eyes(_ c: inout GraphicsContext, h: Double) {
        let blinking = mood == .idle && time.truncatingRemainder(dividingBy: 4.3) < 0.13
        for (x, d, side) in [(-17.0, 29.0, -1.0), (17, 22, 1)] {
            let y = -h * 0.70
            if mood == .asleep || mood == .burping || blinking {
                var lid = Path()
                lid.move(to: CGPoint(x: x - d * 0.42, y: y))
                lid.addQuadCurve(to: CGPoint(x: x + d * 0.42, y: y), control: CGPoint(x: x, y: y + (mood == .burping ? -9 : 7)))
                c.stroke(lid, with: .color(ink), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                continue
            }
            c.drawLayer { l in
                l.clip(to: oval(x, y, d, d))
                l.fill(oval(x, y, d, d), with: .color(bone))
                let look = mood == .chewing ? 0 : sin(time * 0.7) * 3
                l.fill(oval(x + look, y + 4, d * 0.40, d * 0.40), with: .color(ink))
                // Heavy lid, slanting down to the middle. Relaxes once he has been fed.
                let inner = mood == .smug ? 0.02 : 0.10, outer = mood == .smug ? 0.02 : -0.24
                var lid = Path()
                lid.move(to: CGPoint(x: x + side * d, y: y - d))
                lid.addLine(to: CGPoint(x: x - side * d, y: y - d))
                lid.addLine(to: CGPoint(x: x - side * d * 0.5, y: y + d * inner))
                lid.addLine(to: CGPoint(x: x + side * d * 0.5, y: y + d * outer))
                lid.closeSubpath()
                l.fill(lid, with: .color(shade))
                var edge = Path()
                edge.move(to: CGPoint(x: x - side * d * 0.5, y: y + d * inner))
                edge.addLine(to: CGPoint(x: x + side * d * 0.5, y: y + d * outer))
                l.stroke(edge, with: .color(ink), lineWidth: 3)
            }
        }
    }

    private func mouth(_ c: inout GraphicsContext, h: Double) {
        let my = -h * 0.43
        if mood == .chewing || mood == .burping {
            let open = mood == .burping ? 26 : 9 + 9 * abs(sin(time * 9))
            c.fill(oval(0, my, mood == .burping ? 26 : 42, open), with: .color(ink))
            tooth(&c, x: mood == .burping ? 6 : 11, y: my + open * 0.36, height: min(open * 0.6, 11))
            guard mood == .burping else { return }
            for i in 0..<3 {
                let p = (time * 0.8 + Double(i) / 3).truncatingRemainder(dividingBy: 1), r = 5 + p * 10
                c.stroke(oval(24 + p * 38, my - 6 - p * 34 + Double(i) * 5, r, r), with: .color(moss.opacity(1 - p)), lineWidth: 2.5)
            }
            return
        }
        var line = Path()
        if mood == .smug {
            line.move(to: CGPoint(x: -20, y: my + 3))
            line.addCurve(to: CGPoint(x: 25, y: my - 7), control1: CGPoint(x: -4, y: my + 6), control2: CGPoint(x: 16, y: my + 7))
        } else {
            // Crooked scowl, lower on one side
            line.move(to: CGPoint(x: -23, y: my + 9))
            line.addCurve(to: CGPoint(x: 23, y: my + 5), control1: CGPoint(x: -15, y: my - 5), control2: CGPoint(x: 10, y: my - 7))
        }
        c.stroke(line, with: .color(ink), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        tooth(&c, x: 10, y: my + (mood == .smug ? 3 : 0), height: 12)
    }

    private func tooth(_ c: inout GraphicsContext, x: Double, y: Double, height: Double) {
        var t = Path()
        t.move(to: CGPoint(x: x - 5, y: y))
        t.addLine(to: CGPoint(x: x + 1, y: y - height))
        t.addLine(to: CGPoint(x: x + 5, y: y - 0.5))
        t.closeSubpath()
        c.fill(t, with: .color(bone))
    }

    // MARK: Heap

    private enum Junk { case floppy, paper, cable }

    /// Listed in the order they pile up, so the heap shrinks from the top as he eats.
    private static let pile: [(kind: Junk, x: Double, y: Double, turn: Double, front: Bool)] = [
        (.paper, -88, -9, 10, true), (.floppy, 96, -13, 8, true), (.cable, 62, -8, 0, true),
        (.floppy, -112, -14, -14, false), (.paper, 124, -10, 40, true), (.cable, -122, -8, 0, true),
        (.floppy, 108, -36, -18, false), (.paper, -100, -32, 70, false), (.floppy, -84, -36, 22, false),
        (.paper, 88, -44, 120, false), (.floppy, 126, -30, 30, false), (.paper, -126, -28, 200, false),
        (.floppy, -106, -55, -8, false), (.paper, 110, -60, 15, false), (.floppy, 92, -68, 12, false),
        (.paper, -92, -70, 90, false),
    ]

    private func heap(_ c: inout GraphicsContext, front: Bool) {
        let shown = Int((fullness * Double(Self.pile.count)).rounded(.up))
        for (i, item) in Self.pile.prefix(shown).enumerated() where item.front == front {
            c.drawLayer { l in
                l.translateBy(x: item.x, y: item.y)
                l.rotate(by: .degrees(item.turn))
                switch item.kind {
                case .floppy:
                    l.fill(Path(roundedRect: CGRect(x: -13, y: -13, width: 26, height: 26), cornerRadius: 2), with: .color(i % 2 == 0 ? slate : rust))
                    l.fill(Path(CGRect(x: -6, y: -13, width: 13, height: 8)), with: .color(bone.opacity(0.75)))
                    l.fill(Path(CGRect(x: 2, y: -12, width: 3, height: 6)), with: .color(ink))
                    l.fill(Path(CGRect(x: -9, y: 0, width: 18, height: 13)), with: .color(bone))
                case .paper:
                    var ball = Path()
                    for k in 0..<9 {
                        let a = Double(k) / 9 * 2 * .pi, r = 9 + noise(i * 9 + k) * 4
                        let q = CGPoint(x: cos(a) * r, y: sin(a) * r)
                        if k == 0 { ball.move(to: q) } else { ball.addLine(to: q) }
                    }
                    ball.closeSubpath()
                    l.fill(ball, with: .color(Color(red: 0.86, green: 0.81, blue: 0.70)))
                    var crease = Path()
                    crease.move(to: CGPoint(x: -7, y: -3)); crease.addLine(to: CGPoint(x: 1, y: 1)); crease.addLine(to: CGPoint(x: 6, y: -5))
                    crease.move(to: CGPoint(x: 1, y: 1)); crease.addLine(to: CGPoint(x: -2, y: 8))
                    l.stroke(crease, with: .color(ink.opacity(0.35)), lineWidth: 1.5)
                case .cable:
                    var wire = Path()
                    wire.move(to: CGPoint(x: -18, y: 6))
                    wire.addCurve(to: CGPoint(x: 14, y: 4), control1: CGPoint(x: -8, y: -22), control2: CGPoint(x: 2, y: 22))
                    l.stroke(wire, with: .color(ink), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    l.fill(Path(CGRect(x: 12, y: 0, width: 9, height: 8)), with: .color(slate))
                    l.fill(Path(CGRect(x: 21, y: 2, width: 5, height: 4)), with: .color(bone))
                }
            }
        }
    }
}

/// Menu bar silhouette, drawn as a template so it follows the bar's colour.
@MainActor let menuBarIcon: NSImage = {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
        NSColor.black.setFill()
        let body = NSBezierPath()
        body.move(to: NSPoint(x: 9, y: 14))
        body.curve(to: NSPoint(x: 17, y: 5.5), controlPoint1: NSPoint(x: 13.5, y: 14), controlPoint2: NSPoint(x: 17, y: 10))
        body.curve(to: NSPoint(x: 9, y: 1), controlPoint1: NSPoint(x: 17, y: 2), controlPoint2: NSPoint(x: 14, y: 1))
        body.curve(to: NSPoint(x: 1, y: 5.5), controlPoint1: NSPoint(x: 4, y: 1), controlPoint2: NSPoint(x: 1, y: 2))
        body.curve(to: NSPoint(x: 9, y: 14), controlPoint1: NSPoint(x: 1, y: 10), controlPoint2: NSPoint(x: 4.5, y: 14))
        body.fill()
        for (x, top) in [(6.5, 16.0), (9.5, 17.8), (12, 15.8)] {
            let tuft = NSBezierPath()
            tuft.move(to: NSPoint(x: x - 1.6, y: 12)); tuft.line(to: NSPoint(x: x, y: top)); tuft.line(to: NSPoint(x: x + 1.6, y: 12))
            tuft.fill()
        }
        NSGraphicsContext.current?.compositingOperation = .destinationOut
        NSBezierPath(ovalIn: NSRect(x: 4.8, y: 7.6, width: 3.6, height: 3.6)).fill()
        NSBezierPath(ovalIn: NSRect(x: 10.2, y: 8, width: 2.7, height: 2.7)).fill()
        NSBezierPath(roundedRect: NSRect(x: 5.5, y: 4, width: 7, height: 1.4), xRadius: 0.7, yRadius: 0.7).fill()
        return true
    }
    image.isTemplate = true
    image.accessibilityDescription = "Grub"
    return image
}()
