#if os(macOS)
import SwiftUI
import xeerpe

// Games and collectibles: a scratch ticket, holo cards, Game Boy,
// cartoon and comic looks, tape prints.

@MainActor
struct ScratchTicket: View {
    @State private var round = 0
    @State private var scratched = 0.0
    private let prizes = ["€ 5.000", "€ 50", "RITENTA", "€ 1.000.000", "€ 20"]

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            VStack(spacing: 14) {
                ZStack {
                    VStack(spacing: 6) {
                        Text("HAI VINTO").font(.system(.caption, design: .rounded).weight(.heavy)).tracking(4).foregroundStyle(.white.opacity(0.8))
                        Text(prizes[round % prizes.count]).font(.system(size: 52, weight: .black, design: .rounded))
                            .xeerpeFill(.preset(.gold, reacting: .tilt))
                        HStack { ForEach(0..<5) { _ in Image(systemName: "star.fill") } }
                            .font(.title3).xeerpeFill(.preset(.roseGold, reacting: .tilt))
                    }
                }
                .frame(width: 420, height: 220)
                .xeerpe {
                    .preset(.midnight, in: card)
                    .scratch(.preset(.silver, reacting: .touch, in: card), brush: 38, clearAt: 0.6) { scratched = $0 }
                    .feedback(.levelChange, sound: .tick, on: .steps(.binding($scratched), count: 8))
                }
                .id(round)
                HStack {
                    ProgressView(value: scratched).tint(.cyan)
                    Text("\(Int(scratched * 100))%").monospacedDigit().foregroundStyle(.white.opacity(0.7)).frame(width: 44)
                    Button("Nuovo biglietto") { scratched = 0; round += 1 }.buttonStyle(PillButtonStyle())
                }
                .frame(width: 420)
            }
            VStack(alignment: .leading, spacing: 12) {
                heading("Scratch ticket", "Pass the pointer over the silver (on a phone, drag a finger). It ticks every 1/8 and clears itself at 60%. Nuovo biglietto draws another prize.")
                CodeView("""
                ticket.xeerpe {
                    .scratch(.preset(.silver, reacting: .touch),
                             brush: 38, clearAt: 0.6) { scratched = $0 }
                    .feedback(.levelChange, sound: .tick,
                              on: .steps(.binding($scratched), count: 8))
                }
                """)
            }
        }
    }
}

@MainActor
struct GameBoyDemo: View {
    private func card() -> some View {
        HStack(spacing: 14) {
            Image(systemName: "figure.surfing").font(.system(size: 54))
            VStack(alignment: .leading, spacing: 4) {
                Text("Weekend trip").font(.title3.bold())
                Text("Lisbon · 3 nights").font(.callout).opacity(0.85)
            }
            Spacer()
        }
        .foregroundStyle(.white).padding(18).frame(height: 130)
        .xeerpe(XeerpeCatalog["aurora-dream"]!.style(in: tile))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Game Boy", "Brightness mapped onto four colors with an ordered dither; with pixelate before it, the two grids line up.")
            HStack(alignment: .top, spacing: 14) {
                step("card.xeerpe { .dither(.gameBoy) }") { card().xeerpe { .dither(.gameBoy) } }
                step("card.xeerpe { .pixelate(3).dither(.gameBoy, pixel: 3) }") { card().xeerpe { .pixelate(3).dither(.gameBoy, pixel: 3) } }
            }
            HStack(alignment: .top, spacing: 14) {
                step("card.xeerpe(.gameBoy(pixel: 4))") { card().xeerpe(.gameBoy(pixel: 4)) }
                step("card.xeerpe { .dither([.black, .purple, .pink, .white], pixel: 2) }") {
                    card().xeerpe { .dither([.black, .purple, .pink, .white], pixel: 2) }
                }
            }
        }
    }
}

@MainActor
struct ToonDemo: View {
    private func sticker(_ symbol: String, _ colors: [Color]) -> some View {
        Image(systemName: symbol).font(.system(size: 70))
            .foregroundStyle(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            .frame(maxWidth: .infinity).frame(height: 130)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Cartoon", "Flat bands of shade, a thick outline taken from the shape itself, ink where the shade jumps.")
            HStack(alignment: .top, spacing: 14) {
                step("icon.xeerpe { .toon(width: 0, ink: 0) }") {
                    sticker("flame.fill", [.yellow, .orange, .red]).xeerpe { .toon(width: 0, ink: 0) }
                }
                step("icon.xeerpe { .toon(ink: 0) }") {
                    sticker("flame.fill", [.yellow, .orange, .red]).xeerpe { .toon(ink: 0) }
                }
                step("icon.xeerpe { .toon() }") {
                    sticker("leaf.fill", [.mint, .green, Color(red: 0, green: 0.35, blue: 0.2)]).xeerpe { .toon() }
                }
                step("icon.xeerpe { .toon(levels: 3, outline: .white, width: 6) }") {
                    sticker("heart.fill", [.pink, .red]).xeerpe { .toon(levels: 3, outline: .white, width: 6) }
                }
            }
        }
    }
}

/// A game character card, rich enough in shade and color to show the styles.
@MainActor
private func hero() -> some View {
    HStack(spacing: 16) {
        Image(systemName: "figure.martial.arts").font(.system(size: 64))
            .foregroundStyle(LinearGradient(colors: [Color(red: 1, green: 0.85, blue: 0.4), Color(red: 0.95, green: 0.3, blue: 0.2)],
                                            startPoint: .top, endPoint: .bottom))
        VStack(alignment: .leading, spacing: 4) {
            Text("KAITO").font(.system(size: 26, weight: .black, design: .rounded))
            Text("Lv 42 · Storm fist").font(.callout.weight(.semibold)).opacity(0.85)
        }
        .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
        Spacer(minLength: 0)
    }
    .padding(18).frame(height: 130)
    .background(tile.fill(LinearGradient(colors: [Color(red: 0.2, green: 0.45, blue: 0.95), Color(red: 0.55, green: 0.2, blue: 0.7)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing)))
}

@MainActor
struct ComicChains: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Anime, manga, comic", "One chain growing a step at a time, the presets it becomes, then presets chained with other effects and signals.")
            HStack(alignment: .top, spacing: 14) {
                step("card") { hero() }
                step("card.xeerpe { .toon(levels: 3, width: 0, ink: 0) }") { hero().xeerpe { .toon(levels: 3, width: 0, ink: 0) } }
                step("+ outline: .toon(levels: 3, width: 4, ink: 0)") { hero().xeerpe { .toon(levels: 3, width: 4, ink: 0) } }
            }
            HStack(alignment: .top, spacing: 14) {
                step("+ ink and color: .toon(levels: 3, width: 4, ink: 0.15, vivid: 0.5)") {
                    hero().xeerpe { .toon(levels: 3, width: 4, ink: 0.15, vivid: 0.5) }
                }
                step("+ .halftone(size: 4)") { hero().xeerpe { .toon(levels: 3, width: 4, ink: 0.15).halftone(size: 4) } }
                step("+ .halftone(size: 4, colored: true)") {
                    hero().xeerpe { .toon(levels: 4, width: 4, ink: 0.15, vivid: 0.5).halftone(size: 4, colored: true) }
                }
            }
            HStack(alignment: .top, spacing: 14) {
                step("card.xeerpe(.anime())") { hero().xeerpe(.anime()) }
                step("card.xeerpe(.manga())") { hero().xeerpe(.manga()) }
                step("card.xeerpe(.comic())") { hero().xeerpe(.comic()) }
                step("card.xeerpe(.celShaded())") { hero().xeerpe(.celShaded()) }
            }
            HStack(alignment: .top, spacing: 14) {
                step("card.xeerpe(.comic().without(.halftone))") { hero().xeerpe(.comic().without(.halftone)) }
                step("card.xeerpe { .celShaded().crt() }") { hero().xeerpe { .celShaded().crt() } }
                step("card.xeerpe(.manga()\n    .adding { .pixelate(.hover(from: 1, to: 5)) })") {
                    hero().xeerpe(.manga().adding { .pixelate(.hover(from: 1, to: 5)) })
                }
                step("card.xeerpe(.anime()\n    .adding { .tilt3D(.tilt, angle: 14).glare(.tilt) })") {
                    hero().xeerpe(.anime().adding { .tilt3D(.tilt, angle: 14).glare(.tilt) })
                }
            }
        }
    }
}

@MainActor
struct TapePrintDemo: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("VHS and riso", "Two more presets built from small pieces: a tape with bleeding color and rolling tracking, and a two-ink print.")
            HStack(alignment: .top, spacing: 14) {
                step("card.xeerpe { .colorBleed(5) }") { hero().xeerpe { .colorBleed(5) } }
                step("+ .tracking()") { hero().xeerpe { .colorBleed(5).tracking() } }
                step("card.xeerpe(.vhs())") { hero().xeerpe(.vhs()) }
            }
            HStack(alignment: .top, spacing: 14) {
                step("card.xeerpe { .riso() }") { hero().xeerpe { .riso() } }
                step("card.xeerpe(.risograph())") { hero().xeerpe(.risograph()) }
                step("card.xeerpe(.risograph([.orange, .teal])\n    .adding { .tilt3D(.tilt) })") {
                    hero().xeerpe(.risograph([.orange, .teal]).adding { .tilt3D(.tilt) })
                }
            }
        }
    }
}

/// A round blob with `lobes` soft bumps, like a flower or a cloud.
struct Lobes: Shape {
    var lobes = 5
    var depth = 0.16

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY), base = min(rect.width, rect.height) / 2 / (1 + depth)
        let n = 96
        let pts = (0..<n).map { i -> CGPoint in
            let a = Double(i) / Double(n) * 2 * .pi
            let r = base * (1 + depth * cos(Double(lobes) * a))
            return CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a))
        }
        var p = Path()
        p.addLines(pts)
        p.closeSubpath()
        return p
    }
}

/// Black collectible cards that turn with the pointer, each with an
/// inflated glossy character, a holographic name and a glare.
@MainActor
struct HoloCards: View {
    private struct Friend { let name: String, line: String, colors: [Color], figure: AnyView }
    @State private var pick = 0
    private let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

    private var friends: [Friend] {
        [
            Friend(name: "bloomy", line: "A little glow buddy\nto brighten your day.",
                   colors: [Color(red: 1, green: 0.3, blue: 0.8), Color(red: 0.55, green: 0.3, blue: 1), Color(red: 0.25, green: 0.55, blue: 1)],
                   figure: AnyView(Lobes(lobes: 5).fill(AngularGradient(colors: [Color(red: 1, green: 0.3, blue: 0.8), Color(red: 0.55, green: 0.3, blue: 1),
                                                                                  Color(red: 0.25, green: 0.55, blue: 1), Color(red: 1, green: 0.3, blue: 0.8)], center: .center)))),
            Friend(name: "puff", line: "Soft, pale and always\nfloating somewhere.",
                   colors: [Color(red: 0.9, green: 0.92, blue: 1), Color(red: 0.7, green: 0.85, blue: 1)],
                   figure: AnyView(Image(systemName: "cloud.fill").resizable().scaledToFit()
                       .foregroundStyle(LinearGradient(colors: [Color(red: 0.95, green: 0.95, blue: 1), Color(red: 0.7, green: 0.8, blue: 1)], startPoint: .top, endPoint: .bottom)))),
            Friend(name: "volt", line: "Small, quick and\nfull of charge.",
                   colors: [Color(red: 0.6, green: 0.4, blue: 1), Color(red: 0.3, green: 0.9, blue: 1)],
                   figure: AnyView(Image(systemName: "bolt.fill").resizable().scaledToFit()
                       .foregroundStyle(LinearGradient(colors: [Color(red: 0.75, green: 0.5, blue: 1), Color(red: 0.4, green: 0.3, blue: 0.95)], startPoint: .top, endPoint: .bottom)))),
        ]
    }

    private func card(_ f: Friend) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("GLOW\nFRIENDS").font(.system(size: 13, weight: .bold, design: .rounded)).tracking(1.5).foregroundStyle(.white)
            f.figure.frame(width: 170, height: 170)
                .xeerpe { .inflate(depth: 24, light: .tilt, gloss: 0.9, iridescence: 0.7).bloom(radius: 22, intensity: 0.5) }
                .frame(maxWidth: .infinity)
            Text(f.name).font(.system(size: 40, weight: .semibold, design: .rounded))
                .xeerpeFill(.preset(.holographic, reacting: .tilt, strength: 1.4))
            Text(f.line).font(.callout).foregroundStyle(.white.opacity(0.75))
        }
        .padding(22)
        .frame(width: 280, height: 420, alignment: .topLeading)
        .background(Color(white: 0.03), in: shape)
        .xeerpe { .tilt3D(.tilt, angle: 16).glare(.tilt, intensity: 0.3, in: shape) }
        .shadow(color: .black.opacity(0.5), radius: 24, y: 18)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Holo cards", "Collectible cards with inflated characters. Move the pointer over a card to turn it; the gloss, the rainbow rim and the name follow the light.")
            HStack(alignment: .top, spacing: 28) {
                VStack(spacing: 16) {
                    card(friends[pick]).id(pick).transition(.xeerpe(.dither(angle: 90, cell: 5), glow: .white))
                    HStack(spacing: 10) {
                        ForEach(friends.indices, id: \.self) { i in
                            Button { withAnimation(.easeInOut(duration: 0.9)) { pick = i } } label: {
                                Text(friends[i].name).font(.callout).padding(.horizontal, 12).padding(.vertical, 6)
                                    .background(.white.opacity(i == pick ? 0.2 : 0.06), in: Capsule()).foregroundStyle(.white)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                CodeView("""
                figure.xeerpe {
                    .inflate(depth: 24, light: .tilt, gloss: 0.9, iridescence: 0.7)
                    .bloom(radius: 22, intensity: 0.5)
                }
                Text(name).xeerpeFill(.preset(.holographic, reacting: .tilt, strength: 1.4))
                card.xeerpe { .tilt3D(.tilt, angle: 16).glare(.tilt, intensity: 0.3, in: shape) }
                """)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
#endif
