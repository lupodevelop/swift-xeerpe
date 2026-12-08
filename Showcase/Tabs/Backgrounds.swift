#if os(macOS)
import SwiftUI
import xeerpe

// Surfaces: backgrounds made of layers, still or moving.

@MainActor
struct Surfaces: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            Demo("aurora", hint: "pointer pulls the flow", code: "view.xeerpe(.aurora(in: shape))") {
                label("xeerpe", "a preset: .aurora()").xeerpe(.aurora(in: shape))
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 400), spacing: 28)], alignment: .leading, spacing: 32) {
                Demo("magnifier", hint: "hover", code: "view.xeerpe(.magnifier(in: shape))") {
                    VStack(spacing: 8) {
                        Text("Look closer").font(.system(size: 44, weight: .heavy, design: .rounded))
                        Text("A glass lens follows the pointer and magnifies what is under it.")
                            .font(.callout).multilineTextAlignment(.center).padding(.horizontal, 30).opacity(0.85)
                    }
                    .foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .xeerpe(.magnifier(in: shape))
                }
                Demo("pond", hint: "click anywhere", code: "view.xeerpe(.pond(in: shape))") {
                    label("Tap", "the wave bends the liquid too").xeerpe(.pond(in: shape))
                }
                Demo("lava", hint: "hover, then click", code: "view.xeerpe(.lava(in: shape))") {
                    label("72°", "hot").xeerpe(.lava(in: shape))
                }
                Demo("glassPill", hint: "native Liquid Glass over a live background", code: "view.xeerpe(.aurora(speed: 1.2, in: shape))\npill.xeerpe(.glassPill())") {
                    HStack(spacing: 14) {
                        ForEach(["Play", "Share", "More"], id: \.self) { t in
                            Text(t).font(.system(.headline, design: .rounded)).foregroundStyle(.white)
                                .padding(.horizontal, 26).padding(.vertical, 16)
                                .xeerpe(.glassPill())
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .xeerpe(.aurora(speed: 1.2, in: shape))
                }
                Demo("compose your own", hint: "hover", code: "view.xeerpe { .liquid(.ocean, speed: 0.6, in: shape).lens(radius: 70) }") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 22) {
                        ForEach(["flame.fill", "bolt.fill", "heart.fill", "star.fill", "moon.fill", "cloud.fill",
                                 "leaf.fill", "drop.fill", "wind", "sun.max.fill", "snowflake", "sparkles"], id: \.self) {
                            Image(systemName: $0).font(.system(size: 28)).foregroundStyle(.white)
                        }
                    }
                    .padding(28).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .xeerpe { .liquid(.ocean, speed: 0.6, in: shape).lens(radius: 70) }
                }
                Demo("linework", hint: "lines over a slow flow", code: "view.xeerpe(.linework(.ocean, in: shape))") {
                    label("Liveblocks", "case study").xeerpe(.linework(.ocean, in: shape))
                }
                Demo("fluted", hint: "reeded glass over the flow", code: "background.xeerpe(.fluted(.orchid, width: 18, in: shape))") {
                    ZStack {
                        Color.clear.xeerpe(.fluted(.orchid, width: 18, in: shape))
                        label("Reeded", "ribbed glass bends the flow behind it")
                    }
                }
                Demo("glassmorphism", hint: "a frosted pane over moving light", code: "ZStack {\n    blobs\n    card.background(.ultraThinMaterial, in: pane)\n        .xeerpe(.glare(intensity: 0.3, in: pane))\n}") {
                    ZStack {
                        GlassBlobs()
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Frosted").font(.system(size: 34, weight: .bold, design: .rounded))
                            Text("The light behind stays soft; the text stays sharp.").font(.system(.callout, design: .rounded)).opacity(0.75)
                        }
                        .foregroundStyle(.white)
                        .padding(24)
                        .frame(width: 300, alignment: .leading)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0.05)], startPoint: .topLeading, endPoint: .bottomTrailing)))
                        .xeerpe(.glare(intensity: 0.3, in: RoundedRectangle(cornerRadius: 22, style: .continuous)))
                        .environment(\.colorScheme, .dark)
                    }
                    .clipShape(shape)
                }
                Demo("holographic", hint: "move the pointer", code: "view.xeerpe(.holographic())") {
                    label("Foil", "rings bend around the light")
                        .background(LinearGradient(colors: [Color(white: 0.16), Color(white: 0.06)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .xeerpe(.holographic())
                }
                Demo("swirl", hint: "hover to twist", code: "ZStack { lava; label }\n    .compositingGroup()\n    .xeerpe { .swirl(.hover(from: 0, to: 1.8), radius: 170) }") {
                    ZStack {
                        Color.clear.xeerpe(.liquid(.lava, speed: 0.4, in: shape))
                        label("Swirl", "")
                    }
                    .compositingGroup()
                    .xeerpe { .swirl(.hover(from: 0, to: 1.8), radius: 170) }
                }
                Demo("flow lines in color", hint: "lines take the colors in turn", code: "view.xeerpe {\n    .flowLines([.white.opacity(0.4), .cyan.opacity(0.3)], lines: 26, in: shape)\n    .gradient(.aurora, in: shape)\n}") {
                    label("Flow", "").xeerpe {
                        .flowLines([Color.white.opacity(0.4), Color.cyan.opacity(0.3)], lines: 26, in: shape)
                        .gradient(XeerpeGradient(colors: [Color(red: 0.05, green: 0.04, blue: 0.2), Color(red: 0.12, green: 0.05, blue: 0.3)]), in: shape)
                    }
                }
                Demo("starfield", hint: "tilt moves three depths", code: "view.xeerpe { .starfield().gradient(night, in: shape) }") {
                    label("Night", "").xeerpe {
                        .starfield()
                        .gradient(XeerpeGradient(colors: [Color(red: 0.01, green: 0.02, blue: 0.08), Color(red: 0.08, green: 0.05, blue: 0.2)]), angle: 90, in: shape)
                    }
                }
                Demo("dot field", hint: "the pointer spreads the colors", code: "view.xeerpe(.dotField()).background(.black)") {
                    label("Cash", "").xeerpe(.dotField(arrows: false)).background(Color.black).clipShape(shape)
                }
                Demo("matrix", hint: "speed follows the hover", code: "view.xeerpe(.matrix(speed: .hover(from: 0.6, to: 2.5), in: shape))") {
                    label("> ssh", "").xeerpe(.matrix(speed: .hover(from: 0.6, to: 2.5), in: shape))
                }
                Demo("kaleidoscope", hint: "it turns slowly", code: "view.xeerpe {\n    .liquid(.orchid, in: shape)\n    .kaleidoscope(segments: 8, angle: .time(period: 20, from: 0, to: 360, wave: .loop))\n}") {
                    Color.clear.xeerpe {
                        .liquid(.orchid, in: shape)
                        .kaleidoscope(segments: 8, angle: .time(period: 20, from: 0, to: 360, wave: .loop))
                    }
                    .clipShape(shape)
                }
                Demo("guilloche", hint: "move the pointer", code: "view.xeerpe { .guilloche(.white, lines: 24) }") {
                    label("1000", "").background(Color(red: 0.06, green: 0.18, blue: 0.14)).xeerpe { .guilloche(Color(red: 0.7, green: 1, blue: 0.85), lines: 24, intensity: 0.6) }
                        .clipShape(shape)
                }
                Demo("edit a preset", hint: "chains stay editable", code: "view.xeerpe(.pond(in: shape)\n    .without(.distortion).adding { .lens() })") {
                    label("Remix", "pond without the ripple, plus a lens").xeerpe(
                        XeerpeChain.pond(in: shape).without(.distortion).adding { .lens(radius: 80) })
                }
            }
        }
    }
}

/// A small shader editor: pick a palette, then turn distortion, swirl,
/// ribs and grain on one live surface.
struct ShaderDial: View {
    private let palettes: [(String, XeerpePalette)] = [("Moss", [Color(red: 0.05, green: 0.12, blue: 0.06), Color(red: 0.3, green: 0.55, blue: 0.25), Color(red: 0.92, green: 0.9, blue: 0.78), Color(red: 0.6, green: 0.75, blue: 0.4)]),
                                                     ("Aurora", .aurora), ("Ocean", .ocean), ("Orchid", .orchid), ("Lava", .lava)]
    @State private var pick = 0
    @State private var warp = 1.6
    @State private var swirl = 1.5
    @State private var ribs = 0.0
    @State private var grain = 0.12

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Shader dial", "A live surface with its controls: pick a palette, then turn the distortion, the swirl, the reeded glass and the grain. The code under it is the chain you see.")
            HStack(alignment: .top, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(palettes.indices, id: \.self) { i in
                        Button { pick = i } label: {
                            HStack(spacing: 10) {
                                Circle().fill(LinearGradient(colors: palettes[i].1.colors, startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 22, height: 22)
                                Text(palettes[i].0).foregroundStyle(.white.opacity(pick == i ? 1 : 0.55))
                            }
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(pick == i ? Color.white.opacity(0.1) : .clear, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(width: 130, alignment: .leading)
                Color.clear
                    .xeerpe {
                        .liquid(palettes[pick].1, speed: 0.5, warp: .binding($warp), in: shape)
                        .swirl(.binding($swirl), radius: 170)
                        .reeded(.binding($ribs), width: 16)
                        .grain(.binding($grain), animated: false)
                    }
                    .clipShape(shape)
                    .frame(width: 360, height: 300)
                VStack(alignment: .leading, spacing: 14) {
                    dial("Distortion", $warp, 0...4)
                    dial("Swirl", $swirl, -5...5)
                    dial("Ribs", $ribs, 0...1)
                    dial("Grain", $grain, 0...0.5)
                }
                .frame(width: 200)
            }
            .padding(20)
            .background(Color(white: 0.04), in: panel)
            CodeView("""
            view.xeerpe {
                .liquid(.\(palettes[pick].0.lowercased()), speed: 0.5, warp: \(String(format: "%.1f", warp)), in: shape)
                .swirl(\(String(format: "%.1f", swirl)), radius: 170)
                .reeded(\(String(format: "%.2f", ribs)), width: 16)
                .grain(\(String(format: "%.2f", grain)), animated: false)
            }
            """)
        }
    }

    private func dial(_ name: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(name).foregroundStyle(.white.opacity(0.7))
                Spacer()
                Text(String(format: "%.2f", value.wrappedValue)).font(.system(.caption, design: .monospaced)).foregroundStyle(.white.opacity(0.5))
            }
            Slider(value: value, in: range).tint(Color(red: 0.6, green: 0.8, blue: 0.5))
        }
    }
}

@MainActor
private struct Demo<Content: View>: View {
    let title: String, hint: String, code: String
    let content: Content
    init(_ title: String, hint: String, code: String, @ViewBuilder content: () -> Content) {
        self.title = title; self.hint = hint; self.code = code; self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            content.frame(height: 250)
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.system(.headline, design: .rounded)).foregroundStyle(.white)
                Spacer()
                Text(hint).font(.caption).foregroundStyle(.white.opacity(0.5))
            }
            CodeView(code)
        }
    }
}

@MainActor
/// Three soft lights drifting slowly, for a frosted pane to blur.
private struct GlassBlobs: View {
    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            Canvas { c, s in
                c.fill(Path(CGRect(origin: .zero, size: s)), with: .color(Color(red: 0.06, green: 0.05, blue: 0.12)))
                let lights: [(Color, Double, Double, Double)] = [
                    (Color(red: 0.55, green: 0.35, blue: 1), 0.3, 0.35, 0.21),
                    (Color(red: 1, green: 0.45, blue: 0.6), 0.7, 0.6, 0.17),
                    (Color(red: 0.3, green: 0.75, blue: 1), 0.5, 0.3, 0.13),
                ]
                c.addFilter(.blur(radius: 28))
                for (k, l) in lights.enumerated() {
                    let a = t * l.3 + Double(k) * 2
                    let p = CGPoint(x: s.width * (l.1 + 0.22 * cos(a)), y: s.height * (l.2 + 0.25 * sin(a * 1.3)))
                    let r = min(s.width, s.height) * 0.42
                    c.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)), with: .color(l.0))
                }
            }
        }
    }
}

private func label(_ big: String, _ small: String) -> some View {
    VStack(spacing: 6) {
        Text(big).font(.system(size: 54, weight: .bold, design: .rounded))
        Text(small).font(.system(.callout, design: .rounded)).opacity(0.8)
    }
    .foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
}
#endif
