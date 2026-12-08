#if os(macOS)
import SwiftUI
import xeerpe

// Money and cards: a wallet, card finishes, tickets, a gift sent with a
// job, tap to cash, lift to pay, a payment swept from sending to sent and
// a coupon that flies into the total.
// Values that should glide between states go through small Animatable
// views, so withAnimation interpolates them and every frame renders the
// chain at the in-between value.

@MainActor
struct WalletPhone: View {
    @State private var hidden = true
    var body: some View {
        Phone {
            VStack(alignment: .leading, spacing: 16) {
                Text("Wallet").font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(.white).padding(.top, 50)
                VStack(alignment: .leading) {
                    Text("xeerpe").font(.system(.headline, design: .rounded).weight(.heavy))
                    Spacer()
                    Text("•••• 4092").font(.system(.callout, design: .monospaced))
                }
                .foregroundStyle(.black.opacity(0.7)).padding(18).frame(height: 160).frame(maxWidth: .infinity, alignment: .leading)
                .xeerpe(.card(.holographic, .tilt, angle: 16, in: card))
                HStack {
                    VStack(alignment: .leading) {
                        Text("Balance").font(.caption).foregroundStyle(.white.opacity(0.6))
                        Text("€ 12.480,22").font(.system(size: 28, weight: .bold, design: .rounded)).foregroundStyle(.white)
                            .xeerpe { .privacy(hidden, blur: 12) }
                    }
                    Spacer()
                    Button { withAnimation(.smooth(duration: 0.4)) { hidden.toggle() } } label: {
                        Image(systemName: hidden ? "eye.slash" : "eye").font(.title3).foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                }
                Text("Hover a row to peek").font(.caption).foregroundStyle(.white.opacity(0.5))
                ForEach([("cup.and.saucer.fill", "Bar Roma", "-3,20"), ("tram.fill", "ATM Milano", "-2,40"),
                         ("cart.fill", "Esselunga", "-48,15"), ("arrow.down.circle.fill", "Stipendio", "+2.140,00")], id: \.1) { r in
                    HStack {
                        Image(systemName: r.0).frame(width: 26)
                        Text(r.1)
                        Spacer()
                        Text(r.2).monospacedDigit()
                    }
                    .font(.system(size: 14)).foregroundStyle(.white).padding(.vertical, 4)
                    .xeerpe { .privacy(.hover(from: 1, to: 0), blur: 7).feedback(.alignment, sound: .tick, on: .enter) }
                }
                Spacer()
            }
            .padding(.horizontal, 18)
            .background(Color(white: 0.05))
        }
    }
}

@MainActor
struct CardRow: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Cards", "card(preset): a reactive preset, a glare and a 3D tilt in one style. Click one.")
            HStack(spacing: 22) {
                ForEach([(XeerpePreset.holographic, "PLATINUM"), (.blackGold, "PRIVÉ"), (.oilSlick, "NIGHT")], id: \.1) { c in
                    VStack(alignment: .leading) {
                        HStack { Text("xeerpe").font(.system(.headline, design: .rounded).weight(.heavy)); Spacer(); Image(systemName: "wave.3.right") }
                        Spacer()
                        Text("•••• •••• •••• 4092").font(.system(.callout, design: .monospaced))
                        Text(c.1).font(.caption.weight(.bold)).tracking(3).opacity(0.8)
                    }
                    .foregroundStyle(c.0.id == "holographic" ? .black.opacity(0.7) : .white).padding(20).frame(height: 180)
                    .xeerpe {
                        .card(c.0, .tilt, angle: 18, in: card)
                        .scale(.press(from: 1, to: 0.96))
                        .feedback(.impact(weight: .medium), sound: .pop, on: .press)
                    }
                }
            }
            CodeView("""
            cardView.xeerpe {
                .card(.holographic, .tilt, angle: 18)
                .scale(.press(from: 1, to: 0.96))
                .feedback(.impact, sound: .pop, on: .press)
            }
            """)
        }
    }
}

@MainActor
struct TapToCash: View {
    /// Two separate jobs: sending on one phone, receiving on the other.
    /// Each has its own progress and its own timing.
    @State private var send = XeerpeJob<Double>()
    @State private var receive = XeerpeJob<Double>()
    @State private var drag: CGFloat = snapshotProgress == nil ? 0 : 40
    @State private var sendScrub: Double? = snapshotProgress
    @State private var receiveScrub: Double? = snapshotProgress.map { max($0 * 1.4 - 0.4, 0) }
    private let gap: CGFloat = 40
    private let scale: CGFloat = 0.72

    private var ps: Double { sendScrub ?? send.progress }
    private var pr: Double { receiveScrub ?? receive.progress }

    private func screen(sending: Bool) -> some View {
        let p = sending ? ps : pr
        let glow = p > 0 && p < 1 ? 1.0 : 0
        return VStack(spacing: 10) {
            Spacer()
            Text("$20").font(.system(size: 124, weight: .semibold).width(.condensed))
                .xeerpeFill(.preset(.chrome, reacting: .tilt, strength: 1.6))
                .overlay { Text("$20").font(.system(size: 124, weight: .semibold).width(.condensed))
                    .xeerpeFill(.preset(.holographic, reacting: .tilt, strength: 1.4)).opacity(0.4).blendMode(.overlay) }
                .xeerpe { .emboss(depth: 3, light: .tilt).bloom(radius: 10, intensity: glow * 0.35) }
                .xeerpeStream(progress: p, toward: .top, reach: 360, inward: !sending, count: 6000,
                              colors: [.white, Color(white: 0.8), Color(red: 1, green: 0.9, blue: 0.95), Color(red: 0.85, green: 0.95, blue: 1)])
            Text("“Breakfast”").font(.system(.headline, design: .rounded)).foregroundStyle(.white)
            Text(sending ? (send.phase == .done ? "Sent to Dan" : "To Dan") : "From Daniele")
                .font(.callout).foregroundStyle(.white.opacity(0.6))
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.035, green: 0.07, blue: 0.065))
        .xeerpe {
            .starfield(count: 160, color: Color(red: 0.85, green: 0.95, blue: 0.95), speed: 0.8, tilt: .tilt)
            .edgeGlow(XeerpeGlow.ice, intensity: glow * 0.45, width: 3, in: RoundedRectangle(cornerRadius: 46, style: .continuous))
        }
        .overlay(alignment: .top) {
            RadialGradient(colors: [.white.opacity(0.55), Color(red: 0.7, green: 0.85, blue: 1).opacity(0.18), .clear],
                           center: .top, startRadius: 0, endRadius: 110)
                .frame(width: 220, height: 120).blendMode(.plusLighter).opacity(glow).allowsHitTesting(false)
        }
        .animation(.easeOut(duration: 0.4), value: glow)
    }

    private func phone(sending: Bool) -> some View {
        Phone { screen(sending: sending) }
            .scaleEffect(scale).frame(width: 298 * scale, height: 618 * scale)
            .rotationEffect(.degrees(sending ? 90 : -90))
            .frame(width: 618 * scale, height: 298 * scale)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Tap to Cash", "Drag the left phone until the tops touch, or press Tap. The sender's $20 streams out toward the top; a moment later, on its own timing, the receiver's streams in and forms. Nothing crosses between the phones.")
            HStack(spacing: gap - drag) {
                phone(sending: true)
                    .xeerpe { .feedback(.impact(weight: .heavy), sound: .pop, on: .entered(.pending, of: send)) }
                    .gesture(DragGesture()
                        .onChanged { v in
                            guard send.phase == .idle else { return }
                            drag = min(max(v.translation.width, 0), gap)
                            if drag >= gap - 4 { tap() }
                        }
                        .onEnded { _ in if send.phase == .idle { withAnimation(.spring(duration: 0.4)) { drag = 0 } } })
                phone(sending: false)
                    .xeerpe { .feedback(.success, sound: .glass, on: .entered(.done, of: receive)) }
            }
            .frame(maxWidth: .infinity)
            HStack(spacing: 14) {
                Button(send.phase == .idle && sendScrub == nil ? "Tap" : "Again") { send.phase == .idle && sendScrub == nil ? bring() : reset() }
                    .buttonStyle(PillButtonStyle())
                scrubber("send", value: ps) { sendScrub = $0; drag = gap }
                scrubber("receive", value: pr) { receiveScrub = $0; drag = gap }
            }
            CodeView("""
            // Sender: its own job.
            amount.xeerpeStream(progress: .progress(send), toward: .top)
            // Receiver: another job, started when the payment arrives.
            amount.xeerpeStream(progress: .progress(receive), toward: .top, inward: true)
            receiver.xeerpe { .feedback(.success, sound: .glass, on: .entered(.done, of: receive)) }
            """)
        }
    }

    private func scrubber(_ name: String, value: Double, set: @escaping (Double) -> Void) -> some View {
        HStack {
            Text(name).font(.system(.caption, design: .monospaced)).foregroundStyle(.white.opacity(0.5))
            Slider(value: Binding(get: { value }, set: set), in: 0...1)
            Text(String(format: "%.2f", value)).font(.system(.caption, design: .monospaced)).foregroundStyle(.cyan).frame(width: 36)
        }
    }

    private func bring() {
        withAnimation(.easeIn(duration: 0.4)) { drag = gap }
        Task { try? await Task.sleep(for: .milliseconds(400)); tap() }
    }

    private func tap() {
        guard send.phase == .idle else { return }
        drag = gap
        let receive = receive
        send.run { report in
            for k in 1...110 {
                try await Task.sleep(for: .milliseconds(16))
                await report(Double(k) / 110)
                // The payment reaches the other phone partway through.
                if k == 45 { await MainActor.run { Self.arrive(receive) } }
            }
            return 20
        }
    }

    private static func arrive(_ job: XeerpeJob<Double>) {
        job.run { report in
            for k in 1...130 {
                try await Task.sleep(for: .milliseconds(16))
                await report(Double(k) / 130)
            }
            return 20
        }
    }

    private func reset() {
        sendScrub = nil; receiveScrub = nil
        send.cancel(); receive.cancel()
        withAnimation(.spring(duration: 0.5)) { drag = 0 }
    }
}

@MainActor
private func metalFace(ink: Color = .black.opacity(0.65)) -> some View {
    VStack(alignment: .leading) {
        HStack {
            Text("xeerpe").font(.system(.title3, design: .rounded).weight(.heavy))
            Spacer()
            Image(systemName: "wave.3.right").font(.title3)
        }
        Spacer()
        Text("5412 7700 1234 8890").font(.system(.callout, design: .monospaced).weight(.semibold))
        HStack { Text("D. ROSSI"); Spacer(); Text("09/31") }.font(.system(.caption, design: .monospaced))
    }
    .foregroundStyle(ink).padding(20).frame(height: 190)
}

@MainActor
struct MetalCardDemo: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Metal card", "Finishes go in a backdrop: they shape the metal behind the text, never the text. Titanium, then brushed grain, then polished edges, then the preset turning in 3D.")
            HStack(alignment: .top, spacing: 14) {
                step("card.xeerpe {\n    .backdrop { .preset(.titanium, reacting: .tilt, in: shape) }\n}") {
                    metalFace().xeerpe { .backdrop { .preset(.titanium, reacting: .tilt, in: card) } }
                }
                step("    .backdrop { ... .brushed() }") {
                    metalFace().xeerpe { .backdrop { .preset(.titanium, reacting: .tilt, in: card).brushed() } }
                }
            }
            HStack(alignment: .top, spacing: 14) {
                step("    .backdrop { ... .brushed().bevel() }") {
                    metalFace().xeerpe { .backdrop { .preset(.titanium, reacting: .tilt, in: card).brushed().bevel() } }
                }
                step("card.xeerpe(.metalCard(in: shape))") { metalFace().xeerpe(.metalCard(in: card)) }
            }
            HStack(alignment: .top, spacing: 14) {
                step("card.xeerpe(.metalCard(.blackGold, in: shape))") {
                    metalFace(ink: Color(red: 0.95, green: 0.85, blue: 0.6)).xeerpe(.metalCard(.blackGold, in: card))
                }
                step("card.xeerpe {\n    .backdrop { .preset(.titanium, reacting: .tilt, in: shape)\n        .brushed(radial: true).bevel() }\n    .tilt3D(.tilt)\n}") {
                    metalFace().xeerpe {
                        .backdrop { .preset(.titanium, reacting: .tilt, in: card).brushed(radial: true).bevel() }
                        .tilt3D(.tilt)
                    }
                }
            }
        }
    }
}

@MainActor
struct SendGift: View {
    @State private var job = XeerpeJob<Double>()

    private func card() -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: "gift.fill").font(.title2)
            Spacer()
            Text("€ 25").font(.system(size: 30, weight: .bold, design: .rounded))
            Text("Gift card").font(.caption).opacity(0.7)
        }
        .foregroundStyle(.white).padding(14).frame(width: 150, height: 96, alignment: .leading)
        .background(LinearGradient(colors: [Color(red: 1, green: 0.45, blue: 0.4), Color(red: 0.85, green: 0.2, blue: 0.55)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func friend() -> some View {
        VStack(spacing: 6) {
            Circle().fill(LinearGradient(colors: [.teal, .blue], startPoint: .top, endPoint: .bottom))
                .overlay { Text("MR").font(.system(.headline, design: .rounded)).foregroundStyle(.white) }
                .frame(width: 64, height: 64)
            Text("Marta").font(.callout).foregroundStyle(.white.opacity(0.8))
        }
    }

    /// The row at `stage`: 1 dissolves the card, 2 also forms it again by
    /// the friend, 3 also flies the particles between them.
    private func row(_ stage: Int) -> some View {
        HStack(spacing: 0) {
            card().xeerpe { .transferSource(progress: .progress(job)) }
            Spacer()
            Image(systemName: "chevron.right.2").foregroundStyle(.white.opacity(0.25))
            Spacer()
            HStack(spacing: 14) {
                friend()
                card().scaleEffect(0.6).frame(width: 90, height: 58).xeerpe { if stage >= 2 { .transferTarget(progress: .progress(job)) } }
            }
        }
        .padding(.horizontal, 40).padding(.vertical, 18)
        .background(Color(white: 0.1), in: tile)
        .xeerpe { if stage >= 3 { .transfer(progress: .progress(job), colors: [.white, .pink, .orange]) } }
    }

    private func send() {
        job.run { report in
            for k in 1...110 {
                try await Task.sleep(for: .milliseconds(16))
                await report(Double(k) / 110)
            }
            return 25
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Send a gift", "The card turns to dust, forms again by the friend, and the dust flies between them. One job drives all three. Press Send.")
            step("card.xeerpe { .transferSource(progress: .progress(job)) }") { row(1) }
            step("received.xeerpe { .transferTarget(progress: .progress(job)) }") { row(2) }
            step("row.xeerpe { .transfer(progress: .progress(job), colors: [.white, .pink, .orange]) }") { row(3) }
            Button(job.phase == .done ? "Send again" : "Send") { send() }.buttonStyle(PillButtonStyle())
        }
    }
}

@MainActor
struct TicketDemo: View {
    private func ticket(_ strip: XeerpeChain) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text("NEON HARBOR").font(.system(.title3, design: .rounded).weight(.heavy))
                Text("Live at the Docks").font(.callout).opacity(0.7)
                Spacer()
                Text("12 JUL · 21:00").font(.system(.callout, design: .monospaced))
                Text("GATE B · ROW 14 · SEAT 22").font(.system(.caption, design: .monospaced)).opacity(0.7)
            }
            .padding(18).frame(maxWidth: .infinity, alignment: .leading)
            Rectangle().fill(LinearGradient(colors: [Color(white: 0.8), Color(white: 0.5)], startPoint: .top, endPoint: .bottom))
                .frame(width: 44)
                .xeerpe(strip)
        }
        .foregroundStyle(.white).frame(height: 170)
        .background(Color(red: 0.12, green: 0.1, blue: 0.22))
        .clipShape(tile)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Ticket", "A security strip in holo foil that shifts with the light, then glints, then the whole ticket turning. Move the pointer over them.")
            HStack(alignment: .top, spacing: 14) {
                step("strip.xeerpe { .holo() }") { ticket(XeerpeChain { .holo() }) }
                step("strip.xeerpe { .holo().sparkle(density: 0.4) }") { ticket(XeerpeChain { .holo().sparkle(density: 0.4) }) }
                step("ticket.xeerpe { .tilt3D(.tilt, angle: 8) }") {
                    ticket(XeerpeChain { .holo().sparkle(density: 0.4) }).xeerpe { .tilt3D(.tilt, angle: 8) }
                }
            }
        }
    }
}

/// A payment confirmed by lifting the pay button: the higher it goes, the
/// more light pools under it and the brighter the edges of the screen glow.
@MainActor
struct LiftToPay: View {
    @State private var lift = snapshotProgress ?? 0
    @State private var paid = false
    private let reach: Double = 140
    private let teal = Color(red: 0.2, green: 0.95, blue: 0.85)
    private var glow: [Color] { [teal, Color(red: 0.3, green: 0.5, blue: 1), Color(red: 0.62, green: 0.4, blue: 1), .white] }

    private var screen: some View {
        VStack(spacing: 8) {
            Spacer()
            Circle().fill(Color(red: 0.95, green: 0.6, blue: 0.5).gradient).frame(width: 64, height: 64)
                .overlay(Text("M").font(.system(.title, design: .rounded).bold()).foregroundStyle(.white))
            Text(paid ? "Paid" : "Mia Rossi").font(.system(.headline, design: .rounded)).foregroundStyle(.white.opacity(0.7))
                .contentTransition(.opacity)
            Text("$48.00").font(.system(size: 56, weight: .semibold, design: .rounded)).foregroundStyle(.white)
            Text("Dinner at Trattoria").font(.callout).foregroundStyle(.white.opacity(0.5))
            Spacer()
            ZStack {
                // The light pooled under the button grows and brightens as it rises.
                Ellipse().fill(teal)
                    .frame(width: 120 + 90 * lift, height: 26 + 20 * lift)
                    .blur(radius: 18)
                    .opacity(0.25 + 0.75 * lift)
                    .offset(y: 30)
                Label(paid ? "Sent" : "Lift to pay", systemImage: paid ? "checkmark" : "arrow.up")
                    .font(.system(.headline, design: .rounded)).foregroundStyle(.black)
                    .padding(.horizontal, 26).padding(.vertical, 14)
                    .background(Capsule().fill(.white))
                    .xeerpe { .glow(teal, radius: 4 + 22 * lift) }
                    .offset(y: -lift * reach)
                    .gesture(DragGesture()
                        .onChanged { v in if !paid { lift = min(max(-v.translation.height / reach, 0), 1) } }
                        .onEnded { _ in release() })
            }
            .padding(.bottom, 54)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.02, green: 0.03, blue: 0.05))
        .xeerpe {
            // Only while lifted: at rest the glow would run frames to draw nothing.
            if lift > 0 { .edgeGlow(glow, intensity: lift, width: 4, in: RoundedRectangle(cornerRadius: 46, style: .continuous)) }
        }
    }

    private func release() {
        guard !paid else { return }
        if lift > 0.9 {
            paid = true
            withAnimation(.easeOut(duration: 0.3)) { lift = 1 }
            Task {
                try? await Task.sleep(for: .seconds(1.6))
                withAnimation(.easeInOut(duration: 0.8)) { lift = 0 }
                try? await Task.sleep(for: .seconds(1.2))
                paid = false
            }
        } else {
            withAnimation(.spring(duration: 0.4)) { lift = 0 }
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            Phone { screen }
            VStack(alignment: .leading, spacing: 14) {
                heading("Lift to pay", "Drag the button up. Light pools under it and the screen's edges glow with how far it is lifted; let go past the top to pay, anywhere lower and it drops back.")
                CodeView("""
                screen.xeerpe {
                    if lift > 0 { .edgeGlow(colors, intensity: lift, width: 4) }
                }
                button.xeerpe { .glow(teal, radius: 4 + 22 * lift) }
                    .offset(y: -lift * 140)
                """)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// `content(sent)` under a fringe wave at `progress`; it shows the sent
/// state once the band has crossed the middle.
@MainActor
private struct Swept<Content: View>: View, Animatable {
    var progress: Double
    let tint: Color
    let content: (Bool) -> Content

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        content(progress > 0.5).xeerpe { .fringeWave(progress: progress, width: 0.22, amount: 12, tint: tint) }
    }
}

/// A transfer and a notification that turn from sending to sent as a band
/// of blurred, color-split light crosses them.
@MainActor
struct SendingWave: View {
    @State private var progress = snapshotProgress ?? 0
    private let green = Color(red: 0.35, green: 1, blue: 0.55)

    private func row(_ k: String, _ v: String) -> some View {
        HStack { Text(k).foregroundStyle(.white.opacity(0.45)); Spacer(); Text(v).foregroundStyle(.white) }.font(.callout)
    }

    private func transfer(_ sent: Bool) -> some View {
        VStack(spacing: 14) {
            ZStack {
                Circle().fill(sent ? Color(red: 0.2, green: 0.75, blue: 0.35) : Color(red: 0.95, green: 0.7, blue: 0.55)).frame(width: 46, height: 46)
                Image(systemName: sent ? "checkmark" : "person.fill").font(.headline).foregroundStyle(.white)
            }
            Text(sent ? "Sent to Maya Chen" : "Sending to Maya Chen").font(.callout).foregroundStyle(.white.opacity(0.6))
            Text("$1,250.00").font(.system(size: 34, weight: .semibold, design: .rounded)).foregroundStyle(.white)
            VStack(spacing: 10) {
                row("From", "Everyday ·· 4821")
                row(sent ? "Arrived" : "Arrives", sent ? "9:41 AM" : "In seconds")
                row("Fee", "Free")
            }
            .padding(14)
            .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
            Text(sent ? "Done" : "Confirm").font(.system(.headline, design: .rounded)).foregroundStyle(.black)
                .frame(maxWidth: .infinity).padding(.vertical, 12).background(.white, in: Capsule())
        }
        .padding(20)
        .frame(width: 300)
        .background(Color(white: 0.12), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private func toast(_ sent: Bool) -> some View {
        HStack(spacing: 14) {
            Circle().fill(Color(red: 0.16, green: 0.45, blue: 0.85)).frame(width: 40, height: 40)
                .overlay(Image(systemName: sent ? "checkmark" : "dollarsign").font(.headline).foregroundStyle(.white))
            VStack(alignment: .leading, spacing: 2) {
                Text(sent ? "Sent 11.054 USDC" : "Sending 11.054 USDC").font(.headline).foregroundStyle(.white)
                Text("To HTjz…sUjs").font(.callout).foregroundStyle(.white.opacity(0.5))
            }
            Spacer()
        }
        .padding(14)
        .frame(width: 300)
        .background(Color(white: 0.12), in: Capsule())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Sending to sent", "Press Confirm: a band of soft blur and split color sweeps each card, and the state behind it changes as it passes.")
            HStack(alignment: .top, spacing: 28) {
                Swept(progress: progress, tint: green) { transfer($0) }
                VStack(alignment: .leading, spacing: 18) {
                    Swept(progress: progress, tint: Color(red: 0.4, green: 0.7, blue: 1)) { toast($0) }
                    Button(progress > 0.5 ? "Reset" : "Confirm") {
                        if progress > 0.5 { progress = 0 } else { withAnimation(.easeInOut(duration: 1.4)) { progress = 1 } }
                    }
                    .buttonStyle(PillButtonStyle())
                    CodeView("""
                    card.xeerpe {
                        .fringeWave(progress: progress, width: 0.22, amount: 12, tint: green)
                    }
                    withAnimation(.easeInOut(duration: 1.4)) { progress = 1 }
                    """)
                }
            }
        }
    }
}

/// A coupon that turns to sparkles which fly into the order total, where
/// the discount lands.
@MainActor
struct CouponDemo: View {
    @State private var applied = snapshotProgress ?? 0
    private let sparkle: [Color] = [.white, Color(red: 1, green: 0.85, blue: 0.5), Color(red: 0.8, green: 0.6, blue: 1), Color(red: 0.5, green: 0.9, blue: 1)]

    private var coupon: some View {
        HStack(spacing: 12) {
            Image(systemName: "ticket.fill").font(.title2)
            VStack(alignment: .leading, spacing: 2) {
                Text("SPRING10").font(.system(.headline, design: .monospaced))
                Text("10% off your order").font(.caption).opacity(0.8)
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .frame(width: 230, alignment: .leading)
        .background(LinearGradient(colors: [Color(red: 0.55, green: 0.35, blue: 1), Color(red: 1, green: 0.45, blue: 0.7), Color(red: 1, green: 0.7, blue: 0.4)],
                                   startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 16))
    }

    private var total: some View {
        VStack(alignment: .trailing, spacing: 6) {
            Text("Total").font(.callout).foregroundStyle(.white.opacity(0.5))
            Text(applied > 0.9 ? "$63.00" : "$70.00").font(.system(size: 38, weight: .semibold, design: .rounded)).foregroundStyle(.white)
                .contentTransition(.numericText())
            Text("−$7.00 coupon").font(.callout.weight(.semibold)).foregroundStyle(Color(red: 0.5, green: 1, blue: 0.7))
                .xeerpe(animating: applied) { p in .transferTarget(progress: p) }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Coupon", "Apply the coupon: it breaks into sparkles that curve into the total, where the discount forms.")
            HStack(alignment: .top, spacing: 28) {
                VStack(alignment: .leading, spacing: 24) {
                    HStack(alignment: .bottom) {
                        coupon.xeerpe(animating: applied) { p in .transferSource(progress: p) }
                        Spacer()
                        total
                    }
                    .padding(24)
                    .frame(width: 520)
                    .background(Color(white: 0.07), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .xeerpe(animating: applied) { p in .transfer(progress: p, colors: sparkle, count: 320, arc: 0.35) }
                    Button(applied > 0.5 ? "Remove" : "Apply coupon") {
                        withAnimation(.easeInOut(duration: applied > 0.5 ? 0.6 : 1.6)) { applied = applied > 0.5 ? 0 : 1 }
                    }
                    .buttonStyle(PillButtonStyle())
                }
                CodeView("""
                coupon.xeerpe(animating: applied) { p in .transferSource(progress: p) }
                discount.xeerpe(animating: applied) { p in .transferTarget(progress: p) }
                order.xeerpe(animating: applied) { p in .transfer(progress: p, arc: 0.35) }
                """)
            }
        }
    }
}
#endif
