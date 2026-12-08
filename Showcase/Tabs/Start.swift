#if os(macOS)
import SwiftUI
import xeerpe

// How a chain works: one effect per tile, animation and signals that
// drive any parameter, a shader engine taken apart as a chain, then an
// effect written with the app's own Metal shader.

@MainActor
struct BasicsGrid: View {
    @State private var duo = snapshotProgress ?? 0.6

    private func face(_ title: String) -> some View {
        Text(title).font(.system(.headline, design: .rounded)).foregroundStyle(.white)
            .frame(maxWidth: .infinity).frame(height: 110)
    }

    private func filled(_ title: String) -> some View {
        face(title).xeerpe(XeerpeCatalog["aurora-dream"]!.style(in: tile))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Basics", "One tile per basic effect. Hover, tap and move the pointer over them.")
            Grid(horizontalSpacing: 14, verticalSpacing: 14) {
                GridRow {
                    step(".gradient(.aurora, in: tile)") { face("Gradient").xeerpe { .gradient(.aurora, in: tile) } }
                    step(".blur(.hover(from: 6, to: 0))") { filled("Blur").xeerpe { .blur(.hover(from: 6, to: 0)) } }
                    step(".pulse(period: 1.2)") { filled("Pulse").xeerpe { .pulse(period: 1.2) } }
                }
                GridRow {
                    step(".glare(.tilt, in: tile)") { filled("Glare").xeerpe { .glare(.tilt, in: tile) } }
                    step(".ripple()") { filled("Tap me").xeerpe { .ripple() } }
                    step(".glass(in: tile)") {
                        face("Glass").xeerpe { .glass(in: tile) }
                            .background(LinearGradient(colors: [.orange, .pink], startPoint: .leading, endPoint: .trailing).clipShape(tile))
                    }
                }
                GridRow {
                    step(".focusReveal()") { filled("Focus").xeerpe { .focusReveal() } }
                    step(".dotField(origin: .bottom)") { face("Dots").xeerpe { .dotField(origin: .bottom) }.background(Color(white: 0.1)).clipShape(tile) }
                    step(".duo(progress: .binding($duo))") {
                        VStack(spacing: 6) {
                            filled("Duo").xeerpe { .duo(progress: .binding($duo)) }
                            Slider(value: $duo, in: 0...1)
                        }
                    }
                }
            }
        }
    }
}

@MainActor
struct MotionBasics: View {
    @State private var on = false
    @State private var shown = 1.0
    private let curves: [(String, XeerpeCurve)] = [("linear", .linear), ("easeInOut", .easeInOut), ("back", .back), ("bounce", .bounce), ("elastic", .elastic), ("steps(5)", .steps(5))]

    private var badge: some View {
        Text("PRO").font(.system(.title3, design: .rounded).weight(.heavy)).foregroundStyle(.white)
            .padding(.horizontal, 22).padding(.vertical, 12)
            .background(Color(red: 0.35, green: 0.3, blue: 0.95), in: Capsule())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Animation", "Any effect parameter can follow a SwiftUI animation, be bent by a curve, start item by item, or wander on its own.")
            HStack(alignment: .top, spacing: 14) {
                step("badge.xeerpe(animating: on ? 1.0 : 0) { p in\n    .scale(1 + 0.15 * p)\n    .glow(.indigo, radius: 24 * p)\n}\nwithAnimation(.spring(bounce: 0.5)) { on.toggle() }") {
                    badge
                        .xeerpe(animating: on ? 1.0 : 0) { p in .scale(1 + 0.15 * p).glow(Color(red: 0.45, green: 0.4, blue: 1), radius: 24 * p) }
                        .frame(maxWidth: .infinity, minHeight: 150)
                        .contentShape(Rectangle())
                        .onTapGesture { withAnimation(.spring(duration: 0.6, bounce: 0.5)) { on.toggle() } }
                }
                step("flame.xeerpe {\n    .scale(.noise(period: 0.35, from: 0.94, to: 1.08))\n    .glow(.orange, radius: .noise(period: 0.25, from: 6, to: 22))\n}") {
                    Image(systemName: "flame.fill").font(.system(size: 64)).foregroundStyle(.orange.gradient)
                        .xeerpe {
                            .scale(.noise(period: 0.35, from: 0.94, to: 1.08))
                            .glow(.orange, radius: .noise(period: 0.25, from: 6, to: 22, seed: 4))
                        }
                        .frame(maxWidth: .infinity, minHeight: 150)
                }
            }
            HStack(alignment: .top, spacing: 14) {
                step("bar.xeerpe {\n    .reveal(.wipe(), progress: .time(period: 2, wave: .loop).eased(curve))\n}") {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(curves, id: \.0) { name, curve in
                            HStack(spacing: 10) {
                                Text(name).font(.system(.caption, design: .monospaced)).foregroundStyle(.white.opacity(0.6)).frame(width: 76, alignment: .leading)
                                Capsule().fill(Color(red: 0.4, green: 0.8, blue: 1).gradient).frame(height: 10)
                                    .xeerpe { .reveal(.wipe(softness: 0.02), progress: XeerpeValue.time(period: 2, wave: .loop).eased(curve), glow: .clear) }
                            }
                        }
                    }
                    .padding(.vertical, 6)
                }
                step("row.xeerpe(animating: shown) { p in\n    .reveal(.wipe(), progress: XeerpeValue.constant(p).stagger(i, of: 5, spread: 0.7))\n}") {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(0..<5) { i in
                            HStack {
                                Circle().fill(.white.opacity(0.25)).frame(width: 20, height: 20)
                                Text(["Inbox", "Drafts", "Sent", "Archive", "Trash"][i]).foregroundStyle(.white)
                                Spacer()
                            }
                            .padding(8).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
                            .xeerpe(animating: shown) { p in .reveal(.wipe(), progress: XeerpeValue.constant(p).stagger(i, of: 5, spread: 0.7), glow: .clear) }
                        }
                        Button(shown > 0.5 ? "Hide" : "Show") { withAnimation(.easeInOut(duration: 1.2)) { shown = shown > 0.5 ? 0 : 1 } }
                            .buttonStyle(PillButtonStyle())
                    }
                }
            }
        }
    }
}

@MainActor
struct CRTDemo: View {
    private func screen() -> some View {
        VStack(spacing: 6) {
            Text("HIGH SCORE").font(.system(.caption, design: .monospaced)).opacity(0.7)
            Text("028 450").font(.system(size: 34, weight: .heavy, design: .monospaced))
            HStack(spacing: 10) {
                Image(systemName: "gamecontroller.fill")
                Text("PRESS START").font(.system(.callout, design: .monospaced))
            }
            .foregroundStyle(Color(red: 1, green: 0.8, blue: 0.2))
        }
        .foregroundStyle(Color(red: 0.4, green: 1, blue: 0.7))
        .frame(maxWidth: .infinity).frame(height: 150)
        .background(LinearGradient(colors: [Color(red: 0.05, green: 0.08, blue: 0.2), Color(red: 0.2, green: 0.05, blue: 0.25)],
                                   startPoint: .top, endPoint: .bottom))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("CRT", "A shader engine is a chain: each piece is one effect, a preset puts them in order, and you can take any piece out.")
            HStack(alignment: .top, spacing: 14) {
                step("screen.xeerpe { .scanlines() }") { screen().xeerpe { .scanlines() } }
                step("+ .phosphor()") { screen().xeerpe { .scanlines().phosphor() } }
                step("+ .barrel(0.12).vignette(0.45)") { screen().xeerpe { .scanlines().phosphor().barrel(0.12).vignette(0.45) } }
            }
            HStack(alignment: .top, spacing: 14) {
                step("screen.xeerpe(.crt())") { screen().xeerpe(.crt()) }
                step("screen.xeerpe(.crt(roll: 1).without(.vignette))") { screen().xeerpe(.crt(roll: 1).without(.vignette)) }
                step("screen.xeerpe(.crt(curvature: .hover(from: 0.25, to: 0)))") {
                    screen().xeerpe(.crt(curvature: XeerpeValue.hover(from: 0.25, to: 0)))
                }
            }
        }
    }
}

@MainActor
struct ScannerDemo: View {
    private func receipt() -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Caffè Brera").font(.system(.headline, design: .serif))
            Text("Via Fiori Chiari 12, Milano").font(.caption).opacity(0.6)
            Divider().overlay(Color.black.opacity(0.3))
            ForEach([("Cappuccino", "1,80"), ("Brioche", "1,50"), ("Spremuta", "3,50")], id: \.0) { item in
                HStack { Text(item.0); Spacer(); Text(item.1) }.font(.system(.callout, design: .monospaced))
            }
            Divider().overlay(Color.black.opacity(0.3))
            HStack { Text("TOTALE").bold(); Spacer(); Text("€ 6,80").bold() }.font(.system(.callout, design: .monospaced))
        }
        .foregroundStyle(Color(red: 0.2, green: 0.15, blue: 0.1))
        .padding(16).frame(height: 210)
        .background(LinearGradient(colors: [Color(red: 1, green: 0.96, blue: 0.86), Color(red: 0.93, green: 0.86, blue: 0.72)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing), in: tile)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Your own shader", "A receipt scanner drawn by a Metal function of the app, declared once with XeerpeEffect.shader. From then on it chains and takes signals like any effect of the library.")
            CodeView("""
            extension XeerpeEffect {
                static func scan(_ progress: XeerpeValue) -> XeerpeEffect {
                    .shader("scan", claims: ["scan"], inputs: progress.inputs) { ctx in
                        let p = progress.value(in: ctx)
                        return .color(ShaderLibrary.bundle(.module).scan(.boundingRect, .float(p)), enabled: p > 0)
                    }
                }
            }
            """)
            HStack(alignment: .top, spacing: 14) {
                step("receipt.xeerpe { .scan(0.55) }") { receipt().xeerpe { .scan(0.55) } }
                step("receipt.xeerpe {\n    .scan(.time(period: 3, wave: .loop))\n}") { receipt().xeerpe { .scan(.time(period: 3, wave: .loop)) } }
                step("receipt.xeerpe {\n    .scan(.time(period: 3, wave: .loop))\n    .grain(0.15).vignette(0.3)\n}") {
                    receipt().xeerpe { .scan(.time(period: 3, wave: .loop)).grain(0.15).vignette(0.3) }
                }
            }
        }
    }
}
#endif
