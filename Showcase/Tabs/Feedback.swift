#if os(macOS)
import SwiftUI
import AppKit
import xeerpe

// Answers to what the user does: a volume limit, pulses and light, a
// delete confirmed by holding, smoke and sparks, a window that pours into
// the dock.
// Values that should glide between states go through small Animatable
// views, so withAnimation interpolates them and every frame renders the
// chain at the in-between value.

@MainActor
struct VolumeLimit: View {
    @State private var volume = 0.5

    private func meter() -> some View {
        HStack(spacing: 14) {
            Image(systemName: volume > 0.85 ? "speaker.wave.3.fill" : "speaker.wave.2.fill").font(.title2)
            GeometryReader { g in
                Capsule().fill(.white.opacity(0.15))
                    .overlay(alignment: .leading) { Capsule().fill(volume > 0.85 ? Color.orange : .white).frame(width: g.size.width * volume) }
            }
            .frame(height: 8)
        }
        .foregroundStyle(.white).padding(18).frame(height: 70)
        .background(Color(white: 0.12), in: tile)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Volume limit", "The bar glows brighter as the volume rises. Past 85% a haptic and a sound fire once, as it crosses the limit, not on every move.")
            HStack(alignment: .top, spacing: 14) {
                step("bar.xeerpe { .glow(.orange, radius: .binding($volume).mapped(to: 0, 14)) }") {
                    meter().xeerpe { .glow(.orange, radius: .binding($volume).mapped(to: 0, 14)) }
                }
                step("bar.xeerpe {\n    .glow(.orange, radius: .binding($volume).mapped(to: 0, 14))\n    .feedback(.warning, sound: .pop, on: .crossing(.binding($volume), above: 0.85))\n}") {
                    meter().xeerpe {
                        .glow(.orange, radius: .binding($volume).mapped(to: 0, 14))
                        .feedback(.warning, sound: .pop, on: .crossing(.binding($volume), above: 0.85))
                    }
                }
            }
            Slider(value: $volume).frame(width: 320)
        }
    }
}

@MainActor
struct HeartView: View {
    @Binding var bpm: Double
    var body: some View {
        // The rate is a signal: the slider, plus 12 while the pointer is on the card.
        let rate = XeerpeValue.binding($bpm) + .hover(from: 0, to: 10)
        let beat = XeerpeValue.beat(rate)
        Image(systemName: "heart.fill").font(.system(size: 110))
            .foregroundStyle(LinearGradient(colors: [Color(red: 1, green: 0.35, blue: 0.5), Color(red: 0.8, green: 0.05, blue: 0.25)],
                                            startPoint: .top, endPoint: .bottom))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .xeerpe {
                .scale(beat.mapped(to: 1, 1.07))
                .bloom(radius: beat.mapped(to: 12, 30), intensity: beat.mapped(to: 0.35, 0.85))
                .feedback(.impact(weight: .light), on: .beat(rate))
            }
    }
}

@MainActor
struct RateLabel: View {
    @Binding var bpm: Double
    var body: some View {
        HStack {
            Slider(value: $bpm, in: 40...180)
            Text("\(Int(bpm)) bpm").monospacedDigit().foregroundStyle(.white.opacity(0.7)).frame(width: 70)
        }
    }
}

@MainActor
struct PulseAndLight: View {
    @State private var bpm = 54.0
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Pulse and light", "A heart that beats at any rate signal, with a bloom of itself. A screen edge that lights up while you hold it.")
            HStack(alignment: .top, spacing: 24) {
                VStack(alignment: .leading, spacing: 14) {
                    HeartView(bpm: $bpm)
                        .frame(height: 260)
                        .background(card.fill(RadialGradient(colors: [Color(red: 0.25, green: 0.03, blue: 0.08), Color(white: 0.04)],
                                                             center: .center, startRadius: 10, endRadius: 260)))
                        .clipShape(card)
                    RateLabel(bpm: $bpm)
                    CodeView("""
                    let rate = XeerpeValue.binding($bpm) + .hover(from: 0, to: 10)
                    let beat = XeerpeValue.beat(rate)
                    heart.xeerpe {
                        .scale(beat.mapped(to: 1, 1.07))
                        .bloom(radius: beat.mapped(to: 12, 30))
                        .feedback(.impact(weight: .light), on: .beat(rate))
                    }
                    """)
                }
                VStack(alignment: .leading, spacing: 14) {
                    Phone {
                        VStack(spacing: 14) {
                            Spacer()
                            Image(systemName: "waveform").font(.system(size: 40)).foregroundStyle(.white.opacity(0.9))
                                .xeerpe { .scale(XeerpeValue.press(from: 1, to: 1.25)) }
                            Text("Hold to talk").font(.system(.title3, design: .rounded).weight(.semibold)).foregroundStyle(.white)
                            Text("Hover lights the edge, holding turns it on.").font(.callout).foregroundStyle(.white.opacity(0.6))
                            Spacer()
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(red: 0.02, green: 0.02, blue: 0.05))
                        .xeerpe {
                            .edgeGlow(intensity: .max(.hover(from: 0, to: 0.35), .press(from: 0, to: 1)),
                                      width: 6, in: RoundedRectangle(cornerRadius: 46, style: .continuous))
                            .feedback(.levelChange, sound: .pop, on: .press)
                        }
                    }
                    CodeView("""
                    screen.xeerpe {
                        .edgeGlow(intensity: .max(.hover(from: 0, to: 0.35),
                                                  .press(from: 0, to: 1)))
                        .feedback(.levelChange, sound: .pop, on: .press)
                    }
                    """)
                }
                .frame(width: 300)
            }
        }
    }
}

/// The bar of a hold-to-delete button: red segments fill with `progress`
/// and the countdown runs down from `seconds`.
@MainActor
private struct HoldBar: View, Animatable {
    var progress: Double
    let seconds: Double

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let segments = 28, filled = Int((Double(segments) * progress).rounded(.down))
        HStack(spacing: 10) {
            Text(String(format: "%.1fs", seconds * (1 - progress))).font(.system(.callout, design: .monospaced)).foregroundStyle(.white).frame(width: 46)
            HStack(spacing: 2) {
                ForEach(0..<segments, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 1.5).fill(i < filled ? Color(red: 1, green: 0.3, blue: 0.3) : .white.opacity(0.12)).frame(height: 22)
                }
            }
        }
    }
}

/// A destructive confirmation that needs a two-second hold: let go early
/// and the bar drains back; hold through and the dialog crumbles away.
@MainActor
struct HoldToDelete: View {
    @State private var hold = 0.0
    @State private var shown = 1.0
    private let seconds = 2.0

    private var dialog: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 8).fill(Color(red: 1, green: 0.3, blue: 0.3).opacity(0.18)).frame(width: 34, height: 34)
                    .overlay(Image(systemName: "trash").foregroundStyle(Color(red: 1, green: 0.4, blue: 0.4)))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Delete project").font(.headline).foregroundStyle(.white)
                    Text("atlas-web").font(.system(.callout, design: .monospaced)).foregroundStyle(.white.opacity(0.5))
                }
            }
            Text("This removes the project, its 3 deployments and 2 domains. It cannot be undone.")
                .font(.callout).foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
            HoldBar(progress: hold, seconds: seconds)
                .padding(10)
                .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
                .overlay(alignment: .center) {
                    if hold == 0 { Text("Hold to delete").font(.callout.weight(.semibold)).foregroundStyle(.white) }
                }
                .contentShape(Rectangle())
                .onLongPressGesture(minimumDuration: seconds, perform: {
                    withAnimation(.easeInOut(duration: 1.4)) { shown = 0 }
                }, onPressingChanged: { pressing in
                    withAnimation(pressing ? .linear(duration: seconds) : .easeOut(duration: 0.35)) { hold = pressing ? 1 : 0 }
                })
        }
        .padding(20)
        .frame(width: 380)
        .background(Color(white: 0.1), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Hold to delete", "Press and hold the bar for two seconds. Let go early and it drains back; hold through and the dialog crumbles.")
            HStack(alignment: .top, spacing: 28) {
                ZStack {
                    Text("Project deleted").font(.system(.title3, design: .rounded).weight(.semibold)).foregroundStyle(.white.opacity(1 - shown))
                    dialog.xeerpe { .reveal(.dust(angle: 90, grain: 0.8), progress: .binding($shown), glow: Color(red: 1, green: 0.4, blue: 0.4)) }
                }
                VStack(alignment: .leading, spacing: 14) {
                    Button("Reset") { hold = 0; withAnimation(.easeInOut(duration: 0.8)) { shown = 1 } }.buttonStyle(PillButtonStyle())
                    CodeView("""
                    bar.onLongPressGesture(minimumDuration: 2) {
                        withAnimation { shown = 0 }
                    } onPressingChanged: { pressing in
                        withAnimation(pressing ? .linear(duration: 2) : .easeOut) { hold = pressing ? 1 : 0 }
                    }
                    dialog.xeerpe { .reveal(.dust(angle: 90), progress: .binding($shown)) }
                    """)
                }
            }
        }
    }
}

@MainActor
struct SmokeSparksDemo: View {
    private func like() -> some View {
        Image(systemName: "heart.fill").font(.system(size: 56)).foregroundStyle(.pink)
            .frame(maxWidth: .infinity).frame(height: 130)
    }

    private func engine() -> some View {
        HStack(spacing: 12) {
            Image(systemName: "cpu").font(.system(size: 40))
            VStack(alignment: .leading) { Text("GPU 94 °C").font(.headline); Text("Throttling").font(.callout).opacity(0.8) }
            Spacer()
        }
        .foregroundStyle(.white).padding(16).frame(height: 90)
        .background(tile.fill(Color(red: 0.55, green: 0.15, blue: 0.1)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Smoke and sparks", "Sparks burst where you tap; smoke rises from an overheated card. Both stack in one chain.")
            HStack(alignment: .top, spacing: 14) {
                step("like.xeerpe { .sparks() }") { like().xeerpe { .sparks() } }
                step("card.xeerpe { .smoke() }") { engine().xeerpe { .smoke() }.padding(.top, 90) }
                step("card.xeerpe {\n    .smoke(.hover(from: 0.4, to: 1))\n    .sparks(.orange)\n}") {
                    engine().xeerpe { .smoke(.hover(from: 0.4, to: 1)).sparks(.orange) }.padding(.top, 90)
                }
            }
        }
    }
}

@MainActor
struct GenieDemo: View {
    @State private var p = snapshotProgress ?? 0
    @State private var shown = true

    private func doc() -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Q3 report.pdf").font(.headline)
            ForEach(0..<4) { i in RoundedRectangle(cornerRadius: 3).fill(.white.opacity(0.25)).frame(height: 8).padding(.trailing, CGFloat(i * 30)) }
        }
        .foregroundStyle(.white).padding(16).frame(maxWidth: .infinity, alignment: .leading).frame(height: 150, alignment: .top)
        .background(tile.fill(Color(red: 0.15, green: 0.3, blue: 0.6)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Genie", "A window that pours into the dock, as an effect driven by a binding or as a transition.")
            HStack(alignment: .top, spacing: 14) {
                step("doc.xeerpe { .genie(progress: .binding($p), to: UnitPoint(x: 0.8, y: 1)) }") {
                    VStack(spacing: 8) {
                        doc().xeerpe { .genie(progress: .binding($p), to: UnitPoint(x: 0.8, y: 1)) }
                        HStack {
                            Button(p > 0.5 ? "Restore" : "Minimize") { withAnimation(.easeInOut(duration: 0.8)) { p = p > 0.5 ? 0 : 1 } }
                                .buttonStyle(PillButtonStyle())
                            Slider(value: $p, in: 0...1)
                        }
                    }
                }
                step("if shown { doc.transition(.xeerpeGenie(to: .bottom)) }") {
                    VStack(spacing: 8) {
                        ZStack { if shown { doc().transition(.xeerpeGenie(to: .bottom)) } }.frame(height: 150)
                        Button(shown ? "Remove" : "Insert") { withAnimation(.easeInOut(duration: 0.8)) { shown.toggle() } }
                            .buttonStyle(PillButtonStyle())
                    }
                }
            }
        }
    }
}
#endif
