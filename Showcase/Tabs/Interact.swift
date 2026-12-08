#if os(macOS)
import SwiftUI
import xeerpe

// Controls you press, drag and open, each answering with effects from the
// library: a menu that breaks into tiles, buttons, a slider, folders, a card
// pack, a recorder, tabs, a streak, agent cards and an upgrade.

private let rim = Color.white.opacity(0.08)
private let surface = Color(white: 0.05)
private let raised = Color(white: 0.1)
private let accent = Color(red: 0.55, green: 0.5, blue: 1)

/// Sets `value` to 0 at once, then animates it to 1 on the next frame: set
/// in the same update, SwiftUI would merge the two and animate nothing.
@MainActor private func replay(_ value: Binding<Double>, _ animation: Animation) {
    value.wrappedValue = 0
    Task { @MainActor in
        try? await Task.sleep(for: .milliseconds(20))
        withAnimation(animation) { value.wrappedValue = 1 }
    }
}

private extension View {
    /// The one stage every section draws on: a dark panel with a hairline rim.
    func stage() -> some View { background(surface, in: panel).overlay(panel.stroke(rim)) }
}

// MARK: Menu

/// A dropdown whose panel assembles from tiles when it opens and breaks
/// into tiles that fall away when it closes.
struct FlyingMenu: View {
    private let options = ["Newest", "Oldest", "Most liked", "Most shared"]
    @State private var choice = "Newest"
    @State private var open = false
    /// Kept in the hierarchy while the tiles move, after `open` turns off.
    @State private var shown = false
    /// 0 whole, 1 fully broken.
    @State private var falling = 1.0
    @State private var hovered: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Menu", "Open the menu: the panel assembles from falling tiles. Rows light under the pointer; pick one and the panel breaks into tiles that fall away.")
            HStack(alignment: .top, spacing: 28) {
                ZStack(alignment: .top) {
                    Color.clear.frame(width: 340, height: 300)
                    Button { toggle() } label: {
                        HStack(spacing: 8) {
                            Text("Sort").foregroundStyle(.white.opacity(0.5))
                            Text(choice).foregroundStyle(.white)
                            Image(systemName: "chevron.down").font(.caption.bold()).rotationEffect(.degrees(open ? 180 : 0))
                                .foregroundStyle(.white.opacity(0.6))
                        }
                        .font(.system(.body, design: .rounded).weight(.medium))
                        .padding(.horizontal, 18).padding(.vertical, 11)
                        .background(Color(white: 0.13), in: Capsule())
                        .overlay(Capsule().stroke(rim))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 24)
                    if shown {
                        list
                            .padding(.bottom, 140)
                            .xeerpe(animating: falling) { p in .shatter(progress: p, cell: 14, distance: 140) }
                            .padding(.bottom, -140)
                            .padding(.top, 76)
                    }
                }
                .frame(width: 340, height: 300)
                .stage()
                CodeView("""
                list.xeerpe(animating: falling) { p in
                    .shatter(progress: p, cell: 14, distance: 140)
                }  // padded 140 below so the tiles fall in sight
                // open:  falling 1 → 0, easeOut   (tiles land)
                // close: falling 0 → 1, easeIn    (tiles fall)
                """)
            }
        }
    }

    private var list: some View {
        VStack(spacing: 2) {
            ForEach(options, id: \.self) { o in
                Button { pick(o) } label: {
                    HStack {
                        Text(o).foregroundStyle(.white.opacity(0.9))
                        Spacer()
                        if o == choice { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(accent) }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(hovered == o ? Color.white.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { hovered = $0 ? o : (hovered == o ? nil : hovered) }
            }
        }
        .font(.system(.body, design: .rounded))
        .padding(6)
        .frame(width: 220)
        .background(Color(white: 0.15), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(rim))
        .shadow(color: .black.opacity(0.5), radius: 24, y: 12)
    }

    private func toggle() {
        if open { close(); return }
        open = true
        falling = 1
        shown = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(20))
            withAnimation(.easeOut(duration: 0.6)) { falling = 0 }
        }
    }

    private func pick(_ o: String) {
        choice = o
        close()
    }

    private func close() {
        open = false
        withAnimation(.easeIn(duration: 0.8)) { falling = 1 } completion: { if !open { shown = false } }
    }
}

// MARK: Buttons

/// Buttons that answer the pointer and the press, one finish each.
struct ButtonShelf: View {
    @State private var pressed = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Buttons", "Hover and press each one. The finish follows the pointer, the press sinks it.")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 20)], alignment: .leading, spacing: 20) {
                step("Capsule().xeerpe(.inflate(depth: 10))  // behind the label") {
                    stage {
                        Text("Get started").font(.system(.title3, design: .rounded).bold()).foregroundStyle(.white)
                            .padding(.horizontal, 30).padding(.vertical, 16)
                            .background { Capsule().fill(accent).xeerpe { .inflate(depth: 10, iridescence: 0) } }
                            .xeerpe { .scale(.press(from: 1, to: 0.94)) }
                    }
                }
                step(".glare(intensity: 0.5, in: Capsule())") {
                    stage {
                        Text("Collect").font(.system(.title3, design: .rounded).bold()).foregroundStyle(.white)
                            .padding(.horizontal, 36).padding(.vertical, 16)
                            .background(LinearGradient(colors: [Color(white: 0.22), Color(white: 0.1)], startPoint: .top, endPoint: .bottom), in: Capsule())
                            .overlay(Capsule().stroke(.white.opacity(0.15)))
                            .xeerpe { .glare(intensity: 0.5, in: Capsule()).scale(.press(from: 1, to: 0.95)) }
                    }
                }
                step(".borderBeam(width: 1.5, length: 0.35, in: Capsule())") {
                    stage {
                        Text("Ask AI").font(.system(.title3, design: .rounded).bold()).foregroundStyle(.white)
                            .padding(.horizontal, 36).padding(.vertical, 16)
                            .background(Color(white: 0.1), in: Capsule())
                            .xeerpe { .borderBeam(width: 1.5, length: 0.35, in: Capsule()).glow(accent, radius: .hover(from: 0, to: 12)).scale(.press(from: 1, to: 0.95)) }
                    }
                }
                step(".edgeGlow(intensity: .max(.hover(...), .press(...)), in: Capsule())") {
                    stage {
                        Text("Listen").font(.system(.title3, design: .rounded).bold()).foregroundStyle(.white)
                            .padding(.horizontal, 36).padding(.vertical, 16)
                            .background(Color(white: 0.06), in: Capsule())
                            .xeerpe { .edgeGlow(intensity: .max(.hover(from: 0, to: 0.4), .press(from: 0, to: 1)), width: 4, in: Capsule()) }
                    }
                }
                step(".glassPill()  // over a photo") {
                    stage(background: AnyView(LinearGradient(colors: [Color(red: 0.2, green: 0.3, blue: 0.5), Color(red: 0.45, green: 0.35, blue: 0.55)], startPoint: .topLeading, endPoint: .bottomTrailing))) {
                        Text("Continue").font(.system(.title3, design: .rounded).bold()).foregroundStyle(.white)
                            .padding(.horizontal, 32).padding(.vertical, 16)
                            .xeerpe(.glassPill())
                    }
                }
                step(".sparks(count: 24)  // on tap") {
                    stage {
                        Button { pressed += 1 } label: {
                            Label("Like \(pressed)", systemImage: "heart.fill").font(.system(.title3, design: .rounded).bold()).foregroundStyle(.white)
                                .contentTransition(.numericText()).padding(.horizontal, 28).padding(.vertical, 16)
                                .background(Color(red: 0.85, green: 0.3, blue: 0.42), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .xeerpe { .sparks(Color(red: 1, green: 0.7, blue: 0.78), count: 18).scale(.press(from: 1, to: 0.93)) }
                    }
                }
            }
        }
    }

    private func stage(background: AnyView = AnyView(surface), @ViewBuilder _ content: () -> some View) -> some View {
        content().frame(maxWidth: .infinity).frame(height: 130).background(background).clipShape(tile).overlay(tile.stroke(rim))
    }
}

// MARK: Effort slider

/// A slider from faster to smarter: drag the brain; the track fills with
/// sparks of light that grow brighter and busier toward the end.
struct EffortSlider: View {
    @State private var effort = 0.55

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Effort", "Drag the brain. Past the middle the track fills with pixel sparks and the brain glows; the level is a binding every effect reads.")
            HStack(alignment: .top, spacing: 28) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Faster"); Spacer(); Text("Smarter")
                    }
                    .font(.system(.callout, design: .rounded)).foregroundStyle(.white.opacity(0.55))
                    GeometryReader { g in
                        let w = g.size.width
                        ZStack(alignment: .leading) {
                            Capsule().fill(raised)
                            SparkTrack(level: effort).frame(width: 22 + (w - 44) * effort).clipShape(Capsule())
                            Image(systemName: "brain.head.profile").font(.system(size: 22)).foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .background(Color(red: 0.3, green: 0.26, blue: 0.6), in: Circle())
                                .xeerpe { .glow(accent, radius: XeerpeValue.binding($effort) * 16).scale(.press(from: 1, to: 1.12)) }
                                .offset(x: (w - 44) * effort)
                                .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                                    effort = min(max((v.location.x - 22) / (w - 44), 0), 1)
                                })
                        }
                    }
                    .frame(height: 44)
                    Text(effort < 0.33 ? "Quick answer" : effort < 0.7 ? "Thinks a little" : "Galaxy brain")
                        .font(.system(.title3, design: .rounded).bold()).foregroundStyle(.white)
                        .contentTransition(.interpolate).animation(.default, value: effort < 0.33)
                }
                .padding(24)
                .frame(width: 420)
                .stage()
                CodeView("""
                thumb.xeerpe {
                    .glow(.purple, radius: XeerpeValue.binding($effort) * 24)
                    .scale(.press(from: 1, to: 1.12))
                }
                """)
            }
        }
    }
}

/// Pixel sparks on a track, more and brighter with `level`.
private struct SparkTrack: View {
    let level: Double
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            Canvas { c, s in
                c.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(
                    Gradient(colors: [Color(red: 0.16, green: 0.14, blue: 0.3), Color(red: 0.34, green: 0.3, blue: 0.7)]),
                    startPoint: .zero, endPoint: CGPoint(x: s.width, y: 0)))
                let cell = 4.0
                var seed: UInt64 = UInt64(t * 12)
                for y in stride(from: 0.0, to: s.height, by: cell) {
                    for x in stride(from: 0.0, to: s.width, by: cell) {
                        seed = seed &* 6364136223846793005 &+ 1442695040888963407
                        let r = Double(seed >> 40) / Double(1 << 24)
                        if r < level * level * 0.18 * (x / max(s.width, 1)) {
                            c.fill(Path(CGRect(x: x, y: y, width: cell - 1, height: cell - 1)), with: .color(.white.opacity(0.25 + r * 0.5)))
                        }
                    }
                }
            }
        }
    }
}

// MARK: Folders

/// Folders that fan their photos out when opened.
struct FolderCards: View {
    @State private var open: Int?
    private let folders: [(String, [Color])] = [
        ("Trips", [Color(red: 0.75, green: 0.5, blue: 0.4), Color(red: 0.6, green: 0.4, blue: 0.45), Color(red: 0.45, green: 0.35, blue: 0.5)]),
        ("Studio", [Color(red: 0.35, green: 0.5, blue: 0.65), Color(red: 0.3, green: 0.4, blue: 0.6), Color(red: 0.4, green: 0.38, blue: 0.6)]),
        ("Garden", [Color(red: 0.45, green: 0.6, blue: 0.45), Color(red: 0.4, green: 0.55, blue: 0.5), Color(red: 0.6, green: 0.6, blue: 0.4)]),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Folders", "Click a folder: its photos fan out and the folder stands on a glossy floor. Click again to close.")
            HStack(alignment: .top, spacing: 28) {
                HStack(spacing: 34) {
                    ForEach(folders.indices, id: \.self) { i in folder(i) }
                }
                .padding(.horizontal, 30).padding(.top, 70).padding(.bottom, 50)
                .frame(width: 600, height: 300)
                .stage()
                CodeView("""
                photo.xeerpe { .reflection(gap: 6, opacity: 0.25) }
                // open: spring offsets and turns
                """)
            }
        }
    }

    private func folder(_ i: Int) -> some View {
        let isOpen = open == i
        return Button { withAnimation(.spring(response: 0.45, dampingFraction: 0.68)) { open = isOpen ? nil : i } } label: {
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(white: 0.14)).frame(width: 150, height: 110)
                ForEach(0..<3, id: \.self) { k in
                    let spread = Double(k - 1)
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(LinearGradient(colors: [folders[i].1[k], folders[i].1[(k + 1) % 3]], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 84, height: 100)
                        .overlay(Image(systemName: ["photo", "camera", "sparkles"][k]).foregroundStyle(.white.opacity(0.7)))
                        .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
                        .rotationEffect(.degrees(isOpen ? spread * 14 : spread * 3))
                        .offset(x: isOpen ? spread * 46 : spread * 6, y: isOpen ? -64 + abs(spread) * 10 : -34)
                        .zIndex(Double(k))
                }
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(white: 0.2))
                    .frame(width: 150, height: 70)
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(rim))
                    .overlay(Text(folders[i].0).font(.system(.headline, design: .rounded)).foregroundStyle(.white))
                    .xeerpe { .reflection(gap: 6, length: 0.5, opacity: 0.25, blur: 2) }
                    .zIndex(10)
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: Card pack

/// A foil pack: drag across its top to tear it open; the wrapper breaks
/// into tiles and three holographic cards fan out.
struct CardPack: View {
    @State private var tear = 0.0
    @State private var gone = 0.0
    @State private var torn = false
    @State private var opened = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Card pack", "Drag across the top of the pack to tear it. Past the end the wrapper breaks into tiles and the cards come out; tilt them with the pointer.")
            HStack(alignment: .top, spacing: 28) {
                ZStack {
                    ForEach(0..<3, id: \.self) { k in
                        let s = Double(k - 1)
                        cardFace(k)
                            .rotationEffect(.degrees(opened ? s * 12 : 0))
                            .offset(x: opened ? s * 110 : 0, y: opened ? abs(s) * 14 : 0)
                            .opacity(opened ? 1 : 0)
                    }
                    if !torn { pack }
                }
                .frame(width: 560, height: 340)
                .stage()
                .overlay(alignment: .bottomTrailing) {
                    if opened {
                        Button("Reset") { tear = 0; gone = 0; torn = false; withAnimation { opened = false } }
                            .buttonStyle(PillButtonStyle()).padding(16)
                    }
                }
                CodeView("""
                pack.xeerpe(animating: gone) { p in
                    .holoLines(spacing: 6, intensity: 0.25)
                    .shatter(progress: p)
                }
                card.xeerpe { .holoLines(intensity: 0.2).glare(intensity: 0.35).tilt3D(angle: 8) }
                """)
            }
        }
    }

    private var pack: some View {
        GeometryReader { g in
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(colors: [Color(white: 0.2), Color(white: 0.08)], startPoint: .top, endPoint: .bottom))
                VStack(spacing: 6) {
                    Text("GLOW").font(.system(size: 30, weight: .bold, design: .rounded)).tracking(4)
                    Text("3 cards").font(.system(.callout, design: .rounded))
                }
                .foregroundStyle(.white).frame(maxHeight: .infinity)
                // The tear line along the top.
                Rectangle().fill(.white.opacity(0.85)).frame(width: g.size.width * tear, height: 3)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 26)
                Text("tear here →").font(.caption2.bold()).foregroundStyle(.white.opacity(tear > 0 ? 0 : 0.8)).padding(.top, 8)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                guard !opened else { return }
                tear = min(max(v.location.x / g.size.width, tear), 1)
            }.onEnded { _ in
                if tear > 0.9 { open() } else { withAnimation(.spring) { tear = 0 } }
            })
        }
        .frame(width: 180, height: 260)
        .padding(.bottom, 160)
        .xeerpe(animating: gone) { p in .holoLines(spacing: 6, intensity: 0.25).shatter(progress: p, cell: 15, distance: 160) }
        .padding(.bottom, -160)
    }

    private func cardFace(_ k: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: ["flame.fill", "leaf.fill", "drop.fill"][k]).font(.system(size: 44))
                .foregroundStyle(.white.opacity(0.85)).frame(maxWidth: .infinity, maxHeight: .infinity)
            Text(["Ember", "Sprout", "Ripple"][k]).font(.system(.headline, design: .rounded)).foregroundStyle(.white)
            Text("No. 0\(k + 1)").font(.caption).foregroundStyle(.white.opacity(0.6))
        }
        .padding(14)
        .frame(width: 150, height: 210)
        .background(LinearGradient(colors: [Color(white: 0.17), Color(white: 0.09)], startPoint: .top, endPoint: .bottom))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(.white.opacity(0.12)))
        .xeerpe {
            .holoLines(spacing: 5, intensity: 0.2)
            .glare(intensity: 0.35, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .tilt3D(angle: 8)
        }
    }

    private func open() {
        withAnimation(.easeIn(duration: 1)) { gone = 1 } completion: { torn = true }
        withAnimation(.spring(response: 0.6, dampingFraction: 0.7).delay(0.6)) { opened = true }
    }
}

// MARK: Recorder

/// A microphone that grows into a recording bar with a waveform and
/// a timer.
struct GlassRecorder: View {
    @State private var recording = false
    @State private var started = Date()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Recorder", "Click the microphone: it stretches into a bar with a live waveform, a timer and a stop button.")
            HStack(alignment: .top, spacing: 28) {
                bar
                    .frame(width: 440, height: 220)
                    .stage()
                CodeView("""
                wave.xeerpe { .voiceWave(level: micLevel, columns: 22, height: 40) }
                bar.xeerpe {
                    .edgeGlow(intensity: .binding($recording) * 0.5, in: Capsule())
                }
                """)
            }
        }
    }

    private var bar: some View {
        HStack(spacing: 14) {
            Button {
                started = Date()
                withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) { recording.toggle() }
            } label: {
                Image(systemName: recording ? "stop.fill" : "mic.fill").font(.title2).foregroundStyle(recording ? Color(red: 1, green: 0.4, blue: 0.4) : .white)
                    .frame(width: 56, height: 56).contentShape(Circle())
            }
            .buttonStyle(.plain)
            if recording {
                TimelineView(.periodic(from: started, by: 1)) { tl in
                    let s = Int(tl.date.timeIntervalSince(started))
                    Text(String(format: "%d:%02d", s / 60, s % 60)).font(.system(.title3, design: .monospaced)).foregroundStyle(.white)
                }
                .transition(.opacity)
                Color.clear.frame(width: 150, height: 40)
                    .xeerpe { .voiceWave(level: XeerpeValue.noise(period: 0.25, from: 0.35, to: 1), columns: 22, height: 40) }
                    .transition(.opacity)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 6)
        .frame(width: recording ? 320 : 68, height: 68)
        .background(raised, in: Capsule())
        .overlay(Capsule().stroke(rim))
        .xeerpe {
            .edgeGlow(intensity: XeerpeValue.binding($recording) * 0.5, width: 3, in: Capsule())
            .scale(.press(from: 1, to: 0.96))
        }
    }
}

// MARK: Feature tabs

/// A vertical list of features: picking one rebuilds the panel beside it
/// out of dithered blocks.
struct FeatureTabs: View {
    private let features: [(String, String, String, XeerpePalette)] = [
        ("Payments", "creditcard.fill", "Send money in a tap.", .orchid),
        ("Savings", "leaf.fill", "Round up every purchase.", .aurora),
        ("Cards", "rectangle.stack.fill", "Virtual cards on demand.", .ocean),
        ("Insights", "chart.bar.fill", "Know where it goes.", .lava),
    ]
    @State private var selected = 0
    @State private var arrive = 1.0

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Feature tabs", "Pick a feature on the left: the panel rebuilds from big dithered blocks down to the picture.")
            HStack(alignment: .top, spacing: 28) {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(features.indices, id: \.self) { i in
                            Button { select(i) } label: {
                                Label(features[i].0, systemImage: features[i].1)
                                    .font(.system(.body, design: .rounded).weight(selected == i ? .semibold : .regular))
                                    .foregroundStyle(.white.opacity(selected == i ? 1 : 0.5))
                                    .padding(.horizontal, 14).padding(.vertical, 10)
                                    .frame(width: 160, alignment: .leading)
                                    .background(selected == i ? Color.white.opacity(0.1) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    ZStack(alignment: .bottomLeading) {
                        Color.clear.xeerpe(.liquid(features[selected].3, speed: 0.4))
                        LinearGradient(colors: [.black.opacity(0.15), .black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
                        Image(systemName: features[selected].1).font(.system(size: 64, weight: .light)).foregroundStyle(.white.opacity(0.85))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        Text(features[selected].2).font(.system(.title3, design: .rounded).bold()).foregroundStyle(.white).padding(18)
                    }
                    .frame(width: 320, height: 230)
                    .xeerpe(animating: arrive) { p in .progressiveLoad(progress: p, maxCell: 22) }
                    .clipShape(tile)
                }
                .padding(16)
                .stage()
                CodeView("""
                panel.xeerpe(animating: arrive) { p in .progressiveLoad(progress: p) }
                // select: arrive = 0, next frame
                // withAnimation(.easeOut(duration: 0.7)) { arrive = 1 }
                """)
            }
        }
    }

    private func select(_ i: Int) {
        guard i != selected else { return }
        selected = i
        replay($arrive, .easeOut(duration: 0.7))
    }
}

// MARK: Streak

/// A streak in a dynamic-island pill: check in and it opens to show the
/// flame and the week.
struct StreakIsland: View {
    @State private var days = 3
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Streak", "Check in: the island opens, the flame flares and the day is ticked. It folds back after a moment.")
            HStack(alignment: .top, spacing: 28) {
                VStack(spacing: 24) {
                    island
                    HStack(spacing: 10) {
                        Button("Check in") { checkIn() }.buttonStyle(PillButtonStyle())
                        Button("Reset") { withAnimation { days = 0 } }.buttonStyle(PillButtonStyle())
                    }
                }
                .padding(.vertical, 28)
                .frame(width: 440, height: 220, alignment: .top)
                .stage()
                CodeView("""
                flame.xeerpe {
                    .embers(.binding($expanded), height: 30)
                    .glow(.orange, radius: .binding($expanded) * 16)
                }
                """)
            }
        }
    }

    private var island: some View {
        HStack(spacing: 12) {
            Image(systemName: "flame.fill").font(.system(size: expanded ? 30 : 16)).foregroundStyle(.orange)
                .xeerpe {
                    .embers(XeerpeValue.binding($expanded), height: 30)
                    .glow(.orange, radius: XeerpeValue.binding($expanded) * 16)
                }
            Text("\(days)").font(.system(size: expanded ? 30 : 16, weight: .bold, design: .rounded)).foregroundStyle(.white)
                .contentTransition(.numericText())
            if expanded {
                HStack(spacing: 6) {
                    ForEach(0..<7, id: \.self) { d in
                        Circle().fill(d < days % 8 ? Color.orange : .white.opacity(0.2)).frame(width: 10, height: 10)
                    }
                }
                .transition(.opacity.combined(with: .scale))
            }
        }
        .padding(.horizontal, expanded ? 22 : 16).padding(.vertical, expanded ? 18 : 8)
        .background(.black, in: Capsule())
        .overlay(Capsule().stroke(rim))
    }

    private func checkIn() {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { expanded = true; days += 1 }
        Task {
            try? await Task.sleep(for: .seconds(2.2))
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { expanded = false }
        }
    }
}

// MARK: Agent cards

/// Tasks of an agent, each with a glowing bar; run them and they fill at
/// their own pace.
struct AgentCards: View {
    private let tasks: [(String, Color, Double)] = [
        ("Parsing", Color(red: 0.95, green: 0.55, blue: 0.5), 2.2),
        ("Planning", Color(red: 0.45, green: 0.8, blue: 0.6), 3.4),
        ("Reasoning", Color(red: 0.6, green: 0.55, blue: 1), 4.6),
    ]
    /// When the last run started; before any run the bars rest part way.
    @State private var started: Date?
    private let resting = [0.2, 0.05, 0]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Agent cards", "Run the agent: each bar fills at its own pace, a shine runs along it while it works, and the card glows when it is done.")
            HStack(alignment: .top, spacing: 28) {
                VStack(spacing: 12) {
                    TimelineView(.animation(paused: !running)) { tl in
                        VStack(spacing: 12) {
                            ForEach(tasks.indices, id: \.self) { i in row(i, progress(i, at: tl.date)) }
                        }
                    }
                    Button("Run") { run() }.buttonStyle(PillButtonStyle()).frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(18)
                .frame(width: 420)
                .stage()
                CodeView("""
                bar.xeerpe {
                    .glow(color, radius: 6)
                    .shimmer(.white.opacity(0.6), period: 1.4)
                }
                card.xeerpe { .glow(color.opacity(0.35), radius: done ? 12 : 0) }
                """)
            }
        }
    }

    private var running: Bool {
        guard let started else { return false }
        return Date().timeIntervalSince(started) < (tasks.map(\.2).max() ?? 0) + 0.1
    }

    /// Eased share of task `i` done at `date`.
    private func progress(_ i: Int, at date: Date) -> Double {
        guard let started else { return resting[i] }
        let t = min(max(date.timeIntervalSince(started) / tasks[i].2, 0), 1)
        return t * t * (3 - 2 * t)
    }

    private func row(_ i: Int, _ p: Double) -> some View {
        let (name, color, _) = tasks[i]
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(name).font(.system(.headline, design: .rounded)).foregroundStyle(.white.opacity(0.9))
                Spacer()
                Text("\(Int(p * 100))%").font(.system(.callout, design: .monospaced)).foregroundStyle(.white.opacity(0.45))
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.06))
                    Capsule().fill(color).frame(width: max(g.size.width * p, 8))
                        .xeerpe { p < 1 ? XeerpeChain { .glow(color, radius: 6).shimmer(.white.opacity(0.6), period: 1.4) } : XeerpeChain { .glow(color, radius: 6) } }
                }
            }
            .frame(height: 6)
        }
        .padding(14)
        .background(raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(p >= 1 ? color.opacity(0.4) : rim))
        .xeerpe { .glow(color.opacity(0.35), radius: p >= 1 ? 12 : 0) }
    }

    private func run() {
        started = Date()
    }
}

// MARK: Upgrade

/// An upgrade confirmed: iridescent letters that settle out of a blur.
struct UpgradeModal: View {
    @State private var arrive = 1.0
    private let pearl = XeerpeGradient(colors: [Color(white: 0.95), Color(red: 0.75, green: 0.72, blue: 1), Color(white: 0.7), Color(red: 0.7, green: 0.9, blue: 0.95)])

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Upgrade", "Click Upgrade: the PRO letters settle from a blur, then keep a slow pearl sheen.")
            HStack(alignment: .top, spacing: 28) {
                VStack(spacing: 14) {
                    Text("PRO").font(.system(size: 84, weight: .heavy, design: .rounded)).tracking(2)
                        .xeerpe(animating: arrive) { p in
                            .fill(pearl, angle: .time(period: 8, from: 0, to: 360, wave: .loop))
                            .blur((1 - p) * 12)
                            .chromatic((1 - p) * 6)
                            .scale(0.8 + 0.2 * p)
                        }
                    Text("You're all set").font(.system(size: 24, weight: .regular, design: .serif)).foregroundStyle(.white)
                    Text("Every feature is now unlocked.").foregroundStyle(.white.opacity(0.5))
                    Button { replay($arrive, .spring(response: 0.9, dampingFraction: 0.8)) } label: {
                        Text("Upgrade").font(.system(.headline, design: .rounded)).foregroundStyle(.black)
                            .frame(maxWidth: .infinity).padding(.vertical, 14).background(.white, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(28)
                .frame(width: 340)
                .stage()
                CodeView("""
                Text("PRO").xeerpe(animating: arrive) { p in
                    .fill(pearl, angle: .time(period: 8, from: 0, to: 360, wave: .loop))
                    .blur((1 - p) * 12)
                    .chromatic((1 - p) * 6)
                }
                """)
            }
        }
    }
}
#endif
