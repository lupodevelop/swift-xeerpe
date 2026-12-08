#if os(macOS)
import SwiftUI
import xeerpe

// Three short demo loops for GIFs, drawn offscreen frame by frame: a voice
// recorder, a card pack torn open, an orb that thinks.
// Every motion, the pointer included, is a function of p in 0...1.

private let backdrop = Color(red: 0.035, green: 0.035, blue: 0.05)

/// 0 before `a`, 1 after `b`, eased in between.
private func span(_ p: Double, _ a: Double, _ b: Double) -> Double {
    let t = min(max((p - a) / (b - a), 0), 1)
    return t * t * (3 - 2 * t)
}

private func mix(_ a: CGPoint, _ b: CGPoint, _ t: Double) -> CGPoint {
    CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
}

/// The pointer at `at`, sunk a little while `pressed`.
private struct Pointer: View {
    let at: CGPoint
    var pressed = false
    var body: some View {
        Image(systemName: "cursorarrow").font(.system(size: 26)).foregroundStyle(.white)
            .shadow(color: .black.opacity(0.6), radius: 3, y: 1)
            .scaleEffect(pressed ? 0.86 : 1, anchor: .topLeading)
            .position(x: at.x + 9, y: at.y + 13)
    }
}

/// Positions the pointer passes through: `stops` are (p, point) pairs in order.
private func path(_ p: Double, _ stops: [(Double, CGPoint)]) -> CGPoint {
    guard var last = stops.first else { return .zero }
    for stop in stops.dropFirst() {
        if p < stop.0 { return mix(last.1, stop.1, span(p, last.0, stop.0)) }
        last = stop
    }
    return last.1
}

private func pressed(_ p: Double, at clicks: [Double]) -> Bool { clicks.contains { abs(p - $0) < 0.012 } }

// MARK: Title

/// A title card before each demo: the xeerpe wordmark settles out of a blur
/// with a pearl sheen, the demo's name and effects under it; all of it fades
/// out at the end.
struct TitleDemo: View {
    let p: Double
    let title: String
    let effects: String
    private let pearl = XeerpeGradient(colors: [Color(white: 0.95), Color(red: 0.75, green: 0.72, blue: 1), Color(white: 0.72), Color(red: 0.7, green: 0.9, blue: 0.95)])

    var body: some View {
        let arrive = span(p, 0.05, 0.4), leave = span(p, 0.8, 1)
        let ctx = XeerpeContext(time: p * 2, size: CGSize(width: 400, height: 120))
        VStack(spacing: 14) {
            Text("xeerpe").font(.system(size: 96, weight: .heavy, design: .rounded)).tracking(1)
                .xeerpe(XeerpeChain {
                    .fill(pearl, angle: 30 + p * 120)
                    .blur((1 - arrive) * 14)
                    .chromatic((1 - arrive) * 6)
                }, at: ctx)
            Text(title).font(.system(size: 26, weight: .semibold, design: .rounded)).foregroundStyle(.white)
                .opacity(span(p, 0.25, 0.5)).offset(y: 8 * (1 - span(p, 0.25, 0.5)))
            Text(effects).font(.system(size: 15, design: .monospaced)).foregroundStyle(.white.opacity(0.5))
                .opacity(span(p, 0.32, 0.58))
        }
        .opacity(1 - leave)
        .frame(width: 800, height: 450)
        .background(backdrop)
    }
}

// MARK: Recorder

/// A voice memo: the microphone stretches into a bar with a live waveform,
/// a timer and a glowing edge, records a few seconds, and folds back on stop.
struct RecorderDemo: View {
    let p: Double
    private let center = CGPoint(x: 400, y: 225)

    var body: some View {
        let open = span(p, 0.14, 0.27) * (1 - span(p, 0.8, 0.92))
        let width = 92 + (500 - 92) * open
        let pointer = path(p, [(0, CGPoint(x: 560, y: 340)), (0.12, center), (0.3, center), (0.42, CGPoint(x: 300, y: 300)),
                               (0.7, CGPoint(x: 300, y: 300)), (0.77, CGPoint(x: 196, y: 225)), (0.84, CGPoint(x: 196, y: 225)), (1, CGPoint(x: 560, y: 340))])
        let seconds = Int(max(p - 0.27, 0) / (0.8 - 0.27) * 4.9)
        let recording = p > 0.2 && p < 0.86
        let ctx = XeerpeContext(time: p * 5.5, size: CGSize(width: width, height: 92))
        let waveCtx = XeerpeContext(time: p * 5.5, size: CGSize(width: 250, height: 64))
        ZStack(alignment: .topLeading) {
            backdrop
            HStack(spacing: 14) {
                Image(systemName: recording ? "stop.fill" : "mic.fill").font(.system(size: 30))
                    .foregroundStyle(recording ? Color(red: 1, green: 0.42, blue: 0.42) : .white)
                    .frame(width: 80, height: 80)
                if open > 0.6 {
                    Text(String(format: "0:%02d", seconds)).font(.system(size: 28, design: .monospaced)).foregroundStyle(.white)
                    Color.clear.frame(width: 250, height: 64)
                        .xeerpe(.voiceWave(level: XeerpeValue.noise(period: 0.25, from: 0.45, to: 1), columns: 26, height: 64), at: waveCtx)
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 6)
            .frame(width: width, height: 92, alignment: .leading)
            .background(Color(white: 0.11), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.08)))
            .xeerpe(.edgeGlow(intensity: open * 0.6, width: 4, in: Capsule()), at: ctx)
            .position(center)
            Pointer(at: pointer, pressed: pressed(p, at: [0.125, 0.785]))
        }
        .frame(width: 800, height: 450)
    }
}

// MARK: Card pack

/// A foil pack torn along its top; the wrapper shatters and three cards fan
/// out, catching the light as the pointer moves over them.
struct PackDemo: View {
    let p: Double
    private let cardShape = RoundedRectangle(cornerRadius: 14, style: .continuous)

    var body: some View {
        let tearFrom = CGPoint(x: 316, y: 121), tearTo = CGPoint(x: 488, y: 121)
        let orbit = p * .pi * 2 * 1.5
        let pointer = path(p, [(0, CGPoint(x: 250, y: 330)), (0.1, tearFrom), (0.36, tearTo), (0.6, CGPoint(x: 520, y: 330)),
                                (0.75, CGPoint(x: 300, y: 300)), (0.9, CGPoint(x: 470, y: 250)), (1, CGPoint(x: 250, y: 330))])
        let tear = span(p, 0.12, 0.36)
        let gone = pow(min(max((p - 0.38) / 0.26, 0), 1), 1.6)
        let fan = backOut(min(max((p - 0.56) / 0.24, 0), 1))
        // The last frames fade the cards out and the pack back in, so the loop has no seam.
        let reset = span(p, 0.93, 1)
        let light = CGPoint(x: (pointer.x - 400) / 220, y: (pointer.y - 225) / 160)
        let ctx = XeerpeContext(time: p * 5.5, size: CGSize(width: 150, height: 210), tilt: CGPoint(x: light.x + 0.15 * sin(orbit), y: light.y))
        ZStack(alignment: .topLeading) {
            backdrop
            // The wrapper under the cards, so its falling tiles never cross them.
            pack(tear: p > 0.93 ? 0 : tear, gone: p > 0.93 ? 1 - reset : gone, ctx: ctx)
                .position(x: 400, y: 225)
            ForEach(0..<3, id: \.self) { k in
                let s = Double(k - 1)
                card(k, ctx: ctx)
                    .rotationEffect(.degrees(s * 12 * fan))
                    .offset(x: s * 120 * fan, y: abs(s) * 16 * fan)
                    .opacity(min(fan * 1.5, 1) * (1 - reset))
                    .position(x: 400, y: 232)
            }
            Pointer(at: pointer, pressed: p > 0.11 && p < 0.37)
        }
        .frame(width: 800, height: 450)
    }

    /// Overshoots a little and settles, like a spring.
    private func backOut(_ t: Double) -> Double { let c = 1.6; return 1 + (c + 1) * pow(t - 1, 3) + c * pow(t - 1, 2) }

    @ViewBuilder private func pack(tear: Double, gone: Double, ctx: XeerpeContext) -> some View {
        if gone < 1 {
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(colors: [Color(white: 0.2), Color(white: 0.08)], startPoint: .top, endPoint: .bottom))
                VStack(spacing: 6) {
                    Text("GLOW").font(.system(size: 30, weight: .bold, design: .rounded)).tracking(4)
                    Text("3 cards").font(.system(.callout, design: .rounded)).opacity(0.7)
                }
                .foregroundStyle(.white).frame(maxHeight: .infinity)
                Rectangle().fill(.white.opacity(0.85)).frame(width: 180 * tear, height: 3)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 26)
            }
            .frame(width: 180, height: 260)
            .padding(.bottom, 170)
            .xeerpe(XeerpeChain { .holoLines(spacing: 6, intensity: 0.25).shatter(progress: gone, cell: 15, distance: 170) }, at: ctx)
            .padding(.bottom, -170)
        }
    }

    private func card(_ k: Int, ctx: XeerpeContext) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: ["flame.fill", "leaf.fill", "drop.fill"][k]).font(.system(size: 44))
                .foregroundStyle(.white.opacity(0.9)).frame(maxWidth: .infinity, maxHeight: .infinity)
            Text(["Ember", "Sprout", "Ripple"][k]).font(.system(.headline, design: .rounded)).foregroundStyle(.white)
            Text("No. 0\(k + 1)").font(.caption).foregroundStyle(.white.opacity(0.6))
        }
        .padding(14)
        .frame(width: 150, height: 210)
        .background(LinearGradient(colors: [Color(white: 0.17), Color(white: 0.09)], startPoint: .top, endPoint: .bottom))
        .clipShape(cardShape)
        .overlay(cardShape.stroke(.white.opacity(0.12)))
        .xeerpe(XeerpeChain { .holoLines(spacing: 5, intensity: 0.22).glare(intensity: 0.35, in: cardShape).tilt3D(angle: 9) }, at: ctx)
    }
}

// MARK: Thinking orb

/// An orb of dots that ripples while it thinks, drapes while it builds and
/// fills into a red core when it is done; the pointer switches the states.
struct OrbDemo: View {
    let p: Double
    private let states = ["Idle", "Thinking", "Building", "Done"]
    private func pill(_ i: Int) -> CGPoint { CGPoint(x: 400 + (Double(i) - 1.5) * 96, y: 400) }

    var body: some View {
        // Thinking, then Building at 0.27, Done at 0.55, Thinking again at 0.86.
        let toBuild = span(p, 0.27, 0.35), toDone = span(p, 0.55, 0.64), back = span(p, 0.86, 0.95)
        let ripple = max(1 - toBuild, back), drape = toBuild * (1 - toDone), shade = toDone * (1 - back)
        let state = p < 0.27 ? 1 : p < 0.55 ? 2 : p < 0.86 ? 3 : 1
        let pointer = path(p, [(0, CGPoint(x: 600, y: 300)), (0.2, pill(2)), (0.45, pill(2)), (0.53, pill(3)), (0.76, pill(3)),
                               (0.84, pill(1)), (1, CGPoint(x: 600, y: 300))])
        let ctx = XeerpeContext(time: p * 7, size: CGSize(width: 240, height: 240))
        ZStack(alignment: .topLeading) {
            backdrop
            Text(state == 3 ? "DONE" : states[state].uppercased() + "…")
                .font(.system(size: 13, weight: .medium, design: .monospaced)).foregroundStyle(.white.opacity(0.5))
                .position(x: 400, y: 52)
            Circle().fill(RadialGradient(colors: [Color(red: 1, green: 0.3, blue: 0.22), Color(red: 1, green: 0.5, blue: 0.4).opacity(0)],
                                         center: .center, startRadius: 4, endRadius: 90))
                .frame(width: 190, height: 190)
                .scaleEffect(0.3 + 0.7 * shade).opacity(shade)
                .position(x: 400, y: 210)
            Color.clear.frame(width: 240, height: 240)
                .xeerpe(XeerpeChain {
                    .dotSphere(Color(red: 0.95, green: 0.38, blue: 0.32), count: 900, shade: shade, ripple: ripple, drape: drape)
                    .glow(Color(red: 1, green: 0.5, blue: 0.35), radius: 10)
                }, at: ctx)
                .position(x: 400, y: 210)
            segments(state: state, slide: pill(1).x + 96 * (span(p, 0.265, 0.3) + span(p, 0.545, 0.58) - 2 * span(p, 0.855, 0.89)))
            Pointer(at: pointer, pressed: pressed(p, at: [0.265, 0.545, 0.855]))
        }
        .frame(width: 800, height: 450)
    }

    /// The segmented control; its selection slides to `slide` (x).
    private func segments(state: Int, slide: Double) -> some View {
        ZStack {
            Capsule().fill(Color(white: 0.1)).frame(width: 4 * 96 + 8, height: 40)
                .overlay(Capsule().stroke(.white.opacity(0.08)))
            Capsule().fill(Color(white: 0.22)).frame(width: 92, height: 32)
                .position(x: slide, y: 20)
                .frame(width: 800, height: 40)
            HStack(spacing: 0) {
                ForEach(states.indices, id: \.self) { i in
                    Text(states[i]).font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(i == state ? 1 : 0.5)).frame(width: 96)
                }
            }
        }
        .frame(width: 800, height: 40)
        .position(x: 400, y: 400)
    }
}
#endif
