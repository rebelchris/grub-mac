import SwiftUI

public enum Mood: Sendable { case idle, chewing, burping, asleep }

/// Grub: a squat plum-coloured blob with mossy tufts, odd eyes and one snaggletooth.
struct GrubView: View {
    let mood: Mood
    /// 0 is peckish, 1 is stuffed.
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
    let belly = Color(red: 0.62, green: 0.48, blue: 0.63)
    let moss = Color(red: 0.50, green: 0.58, blue: 0.27)
    let ink = Color(red: 0.17, green: 0.10, blue: 0.20)
    let bone = Color(red: 0.97, green: 0.93, blue: 0.82)

    func draw(in c: inout GraphicsContext, size: CGSize) {
        let s = size.height / 160
        c.translateBy(x: size.width / 2, y: size.height - 10 * s)
        c.scaleBy(x: s, y: s)

        let speed = mood == .chewing ? 11.0 : mood == .asleep ? 1.3 : 2.2
        let breath = sin(time * speed) * (mood == .chewing ? 0.035 : 0.015)
        let w = (112 + 56 * fullness) * (1 + breath), h = 112 * (1 - breath)
        func oval(_ x: Double, _ y: Double, _ rw: Double, _ rh: Double) -> Path {
            Path(ellipseIn: CGRect(x: x - rw / 2, y: y - rh / 2, width: rw, height: rh))
        }

        // Feet
        for side in [-1.0, 1] { c.fill(oval(side * w * 0.24, -4, 34, 16), with: .color(ink)) }

        // Moss tufts, behind the body so they grow out of it
        for (i, x) in [-0.24, -0.1, 0.05, 0.2].enumerated() {
            let sway = sin(time * 1.6 + Double(i)) * 2
            let base = CGPoint(x: x * w, y: -h * 0.88), tall = [16.0, 26, 21, 13][i]
            var tuft = Path()
            tuft.move(to: CGPoint(x: base.x - 9, y: base.y + 8))
            tuft.addQuadCurve(to: CGPoint(x: base.x + sway + x * 20, y: base.y - tall), control: CGPoint(x: base.x - 9, y: base.y - tall * 0.6))
            tuft.addQuadCurve(to: CGPoint(x: base.x + 9, y: base.y + 8), control: CGPoint(x: base.x + 11, y: base.y - tall * 0.4))
            c.fill(tuft, with: .color(moss))
        }

        // Body: narrow shoulders, heavy bottom
        var body = Path()
        body.move(to: CGPoint(x: 0, y: -h))
        body.addCurve(to: CGPoint(x: w / 2, y: -h * 0.34), control1: CGPoint(x: w * 0.30, y: -h), control2: CGPoint(x: w * 0.47, y: -h * 0.70))
        body.addCurve(to: CGPoint(x: 0, y: -4), control1: CGPoint(x: w * 0.53, y: -h * 0.06), control2: CGPoint(x: w * 0.32, y: -4))
        body.addCurve(to: CGPoint(x: -w / 2, y: -h * 0.34), control1: CGPoint(x: -w * 0.32, y: -4), control2: CGPoint(x: -w * 0.53, y: -h * 0.06))
        body.addCurve(to: CGPoint(x: 0, y: -h), control1: CGPoint(x: -w * 0.47, y: -h * 0.70), control2: CGPoint(x: -w * 0.30, y: -h))
        c.fill(body, with: .color(plum))
        c.drawLayer { layer in
            layer.clip(to: body)
            layer.fill(oval(0, 4, w * 0.72, h * 0.62), with: .color(belly))
            layer.fill(oval(w * 0.42, -h * 0.52, 16, 12), with: .color(moss))
            layer.fill(oval(w * 0.36, -h * 0.40, 8, 6), with: .color(moss))
        }

        // Odd eyes
        let blink = mood == .asleep || (mood == .idle && time.truncatingRemainder(dividingBy: 4.3) < 0.13)
        for (x, d) in [(-17.0, 27.0), (17, 20)] {
            let y = -h * 0.70
            if blink || mood == .burping {
                var lid = Path()
                lid.move(to: CGPoint(x: x - d * 0.42, y: y))
                lid.addQuadCurve(to: CGPoint(x: x + d * 0.42, y: y), control: CGPoint(x: x, y: y + (mood == .burping ? -9 : 7)))
                c.stroke(lid, with: .color(ink), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
            } else {
                c.fill(oval(x, y, d, d), with: .color(bone))
                let look = mood == .chewing ? 0 : sin(time * 0.7) * 3
                c.fill(oval(x + look, y + (mood == .chewing ? 4 : 1), d * 0.42, d * 0.42), with: .color(ink))
            }
        }

        // Mouth
        let my = -h * 0.43
        switch mood {
        case .chewing, .burping:
            let open = mood == .burping ? 26 : 9 + 9 * abs(sin(time * 9))
            let width = mood == .burping ? 26.0 : 42
            c.fill(oval(0, my, width, open), with: .color(ink))
            tooth(&c, x: mood == .burping ? 6 : 11, y: my + open * 0.36, height: min(open * 0.6, 11))
            if mood == .burping {
                for i in 0..<3 {
                    let p = (time * 0.8 + Double(i) / 3).truncatingRemainder(dividingBy: 1), r = 5 + p * 10
                    c.stroke(oval(24 + p * 38, my - 6 - p * 34 + Double(i) * 5, r, r), with: .color(moss.opacity(1 - p)), lineWidth: 2.5)
                }
            }
        case .idle, .asleep:
            var smile = Path()
            smile.move(to: CGPoint(x: -23, y: my - 3))
            smile.addQuadCurve(to: CGPoint(x: 23, y: my - 5), control: CGPoint(x: 2, y: my + (mood == .asleep ? 5 : 13)))
            c.stroke(smile, with: .color(ink), style: StrokeStyle(lineWidth: 4, lineCap: .round))
            tooth(&c, x: 11, y: my + (mood == .asleep ? 0 : 2), height: 12)
        }
    }

    private func tooth(_ c: inout GraphicsContext, x: Double, y: Double, height: Double) {
        var t = Path()
        t.move(to: CGPoint(x: x - 5, y: y))
        t.addLine(to: CGPoint(x: x + 1, y: y - height))
        t.addLine(to: CGPoint(x: x + 5, y: y - 0.5))
        t.closeSubpath()
        c.fill(t, with: .color(bone))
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
