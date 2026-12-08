#if os(macOS)
import SwiftUI
import xeerpe

// Mix: chains built by hand. A mixer to stack effects on a subject, the
// recipes behind a few looks taken apart one effect at a time, and two looks
// crossed into a hybrid. Everything here is a list of steps over the public
// API; the code shown is the chain that runs, with its colors named.

@MainActor
enum Mix {
    /// One effect or preset the mixer can stack, with its strongest knob
    /// mapped to 0...1.
    struct Atom: Identifiable {
        let id: String
        let group: String
        let initial: Double
        let tunable: Bool
        let make: @MainActor (Double) -> XeerpeChain
        let code: (Double) -> String
    }

    struct Step: Identifiable {
        let id = UUID()
        var atom: Atom
        var amount: Double
        init(_ atom: Atom, amount: Double? = nil) { self.atom = atom; self.amount = amount ?? atom.initial }
    }

    /// A step that clashes with an earlier one: both claim `property`.
    struct Conflict: Hashable {
        let first: Int, second: Int, property: String
    }

    enum Subject: String, CaseIterable, Identifiable {
        case photo = "Photo", card = "Card", metal = "Metal", title = "Title", orb = "Orb"
        var id: String { rawValue }
    }

    struct Look: Identifiable {
        var id: String { name }
        let name: String
        let from: String
        let subject: Subject
        let steps: [Step]
    }

    static let groups = ["Color", "Texture", "Distort", "Light", "Overlay", "Preset"]

    static func atom(_ id: String) -> Atom? { atoms.first { $0.id == id } }

    /// The look called `name`, or the first one.
    static func look(_ name: String) -> Look { looks.first { $0.name == name } ?? looks[0] }

    static func chain(_ steps: [Step]) -> XeerpeChain {
        steps.reduce(XeerpeChain()) { $0.appending($1.atom.make($1.amount)) }
    }

    static func code(_ steps: [Step]) -> String {
        guard !steps.isEmpty else { return "view" }
        return (["view.xeerpe {"] + steps.map { "    " + $0.atom.code($0.amount) } + ["}"]).joined(separator: "\n")
    }

    /// The chain's conflicts, each moved from the effects to the steps that
    /// added them.
    static func conflicts(_ steps: [Step]) -> [Conflict] {
        var owner: [Int] = []
        for (i, s) in steps.enumerated() { owner += Array(repeating: i, count: s.atom.make(s.amount).effects.count) }
        var out: [Conflict] = []
        for c in chain(steps).conflicts {
            let a = owner[c.first], b = owner[c.second]
            let k = Conflict(first: min(a, b), second: max(a, b), property: c.property.rawValue)
            if !out.contains(k) { out.append(k) }
        }
        return out
    }

    /// `b` laid over `a`: the steps of `a` that clash with any of `b` drop
    /// out, the rest stay in order, then all of `b`.
    static func hybrid(_ a: Look, _ b: Look) -> Look {
        var kept: [Step] = []
        for s in a.steps where conflicts([s] + b.steps).allSatisfy({ $0.first != 0 }) && conflicts(kept + [s]).isEmpty {
            kept.append(s)
        }
        return Look(name: "\(a.name) × \(b.name)", from: "", subject: a.subject, steps: kept + b.steps)
    }

    /// Two to four steps from different groups, in group order, with no
    /// conflicts.
    static func shuffle(using rng: inout some RandomNumberGenerator) -> [Step] {
        for _ in 0..<100 {
            let n = Int.random(in: 2...4, using: &rng)
            let picked = groups.shuffled(using: &rng).prefix(n).sorted { groups.firstIndex(of: $0)! < groups.firstIndex(of: $1)! }
            let steps = picked.compactMap { g in atoms.filter { $0.group == g }.randomElement(using: &rng) }.map { Step($0) }
            if conflicts(steps).isEmpty { return steps }
        }
        return [Step(atom("grain")!), Step(atom("holo")!)]
    }

    /// SplitMix64, so a shuffle can be replayed.
    struct Seeded: RandomNumberGenerator {
        var state: UInt64
        init(seed: UInt64) { state = seed }
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    static func n(_ x: Double) -> String {
        let v = (x * 100).rounded() / 100
        return v == v.rounded() ? String(Int(v)) : String(v)
    }

    private static let violet = Color(red: 0.55, green: 0.4, blue: 1)

    private static func def(_ id: String, _ group: String, _ initial: Double, tunable: Bool = true,
                             _ make: @escaping @MainActor (Double) -> XeerpeChain, _ code: @escaping (Double) -> String) -> Atom {
        Atom(id: id, group: group, initial: initial, tunable: tunable, make: make, code: code)
    }

    private static func preset(_ id: String, _ make: @escaping @MainActor () -> XeerpeChain) -> Atom {
        def(id, "Preset", 1, tunable: false, { _ in make() }, { _ in ".\(id)()" })
    }

    static let atoms: [Atom] = [
        def("grade", "Color", 0.6, { a in XeerpeChain { .grade(contrast: a * 0.5, saturation: a * 0.6, warmth: a * 0.3) } },
             { ".grade(contrast: \(n($0 * 0.5)), saturation: \(n($0 * 0.6)), warmth: \(n($0 * 0.3)))" }),
        def("duotone", "Color", 1, { a in XeerpeChain { .gradientMap([Color(red: 0.1, green: 0.12, blue: 0.4), Color(red: 0.75, green: 0.85, blue: 1)], amount: a) } },
             { ".gradientMap([navy, ice], amount: \(n($0)))" }),
        def("acid", "Color", 1, { a in XeerpeChain { .gradientMap([Color(red: 0.2, green: 0.05, blue: 0.35), Color(red: 0.55, green: 0.4, blue: 1), Color(red: 0.6, green: 1, blue: 0.4)], amount: a) } },
             { ".gradientMap([plum, violet, lime], amount: \(n($0)))" }),
        def("fire", "Color", 1, { a in XeerpeChain { .gradientMap([.black, Color(red: 0.7, green: 0.1, blue: 0.2), .orange, Color(red: 1, green: 0.95, blue: 0.6)], amount: a) } },
             { ".gradientMap([.black, crimson, .orange, cream], amount: \(n($0)))" }),
        def("amber", "Color", 1, { a in XeerpeChain { .gradientMap([.black, Color(red: 1, green: 0.62, blue: 0.1)], amount: a) } },
             { ".gradientMap([.black, amber], amount: \(n($0)))" }),
        def("vignette", "Color", 0.6, { a in XeerpeChain { .vignette(a) } }, { ".vignette(\(n($0)))" }),

        def("grain", "Texture", 0.4, { a in XeerpeChain { .grain(a * 0.6) } }, { ".grain(\(n($0 * 0.6)))" }),
        def("halftone", "Texture", 0.3, { a in XeerpeChain { .halftone(size: 3 + a * 7, colored: true) } }, { ".halftone(size: \(n(3 + $0 * 7)), colored: true)" }),
        def("colorDither", "Texture", 0.4, { a in XeerpeChain { .colorDither(levels: 3, pixel: 1 + a * 4) } }, { ".colorDither(levels: 3, pixel: \(n(1 + $0 * 4)))" }),
        def("ascii", "Texture", 0.3, { a in XeerpeChain { .ascii(cell: 6 + a * 10, colored: true) } }, { ".ascii(cell: \(n(6 + $0 * 10)), colored: true)" }),
        def("sketch", "Texture", 0.5, { a in XeerpeChain { .sketch(strength: 0.5 + a * 2) } }, { ".sketch(strength: \(n(0.5 + $0 * 2)))" }),
        def("crumple", "Texture", 0.5, { a in XeerpeChain { .crumple(a) } }, { ".crumple(\(n($0)))" }),
        def("scanlines", "Texture", 0.5, { a in XeerpeChain { .scanlines(intensity: a * 0.6) } }, { ".scanlines(intensity: \(n($0 * 0.6)))" }),

        def("pixelate", "Distort", 0.3, { a in XeerpeChain { .pixelate(1 + a * 12) } }, { ".pixelate(\(n(1 + $0 * 12)))" }),
        def("chromatic", "Distort", 0.4, { a in XeerpeChain { .chromatic(a * 12) } }, { ".chromatic(\(n($0 * 12)))" }),
        def("glitch", "Distort", 0.5, { a in XeerpeChain { .glitch(a) } }, { ".glitch(\(n($0)))" }),
        def("kaleidoscope", "Distort", 0.3, { a in XeerpeChain { .kaleidoscope(segments: 3 + Int(a * 9)) } }, { ".kaleidoscope(segments: \(3 + Int($0 * 9)))" }),
        def("blur", "Distort", 0.3, { a in XeerpeChain { .blur(a * 12) } }, { ".blur(\(n($0 * 12)))" }),
        def("lens", "Distort", 0.5, { a in XeerpeChain { .lens(strength: a) } }, { ".lens(strength: \(n($0)))" }),
        def("swirl", "Distort", 0.4, { a in XeerpeChain { .swirl(a * 5, radius: 90) } }, { ".swirl(\(n($0 * 5)), radius: 90)" }),
        def("reeded", "Distort", 0.6, { a in XeerpeChain { .reeded(a, width: 12) } }, { ".reeded(\(n($0)), width: 12)" }),
        def("shatter", "Distort", 0.3, { a in XeerpeChain { .shatter(progress: XeerpeValue.constant(a * 0.8), cell: 8, distance: 30) } }, { ".shatter(progress: \(n($0 * 0.8)), cell: 8, distance: 30)" }),

        def("glow", "Light", 0.5, { a in XeerpeChain { .glow(violet, radius: 4 + a * 30) } }, { ".glow(violet, radius: \(n(4 + $0 * 30)))" }),
        def("bloom", "Light", 0.5, { a in XeerpeChain { .bloom(radius: 6 + a * 30, intensity: a) } }, { ".bloom(radius: \(n(6 + $0 * 30)), intensity: \(n($0)))" }),
        def("holo", "Light", 0.7, { a in XeerpeChain { .holo(.tilt, intensity: a) } }, { ".holo(.tilt, intensity: \(n($0)))" }),
        def("foil", "Light", 0.5, { a in XeerpeChain { .foil(crinkle: a) } }, { ".foil(crinkle: \(n($0)))" }),
        def("chrome", "Light", 1, tunable: false, { _ in XeerpeChain { .chrome() } }, { _ in ".chrome()" }),
        def("pearl", "Light", 0.6, { a in XeerpeChain { .pearl(.tilt, intensity: a) } }, { ".pearl(.tilt, intensity: \(n($0)))" }),
        def("glare", "Light", 0.5, { a in XeerpeChain { .glare(.tilt, intensity: a) } }, { ".glare(.tilt, intensity: \(n($0)))" }),
        def("sparkle", "Light", 0.5, { a in XeerpeChain { .sparkle(.tilt, density: a) } }, { ".sparkle(.tilt, density: \(n($0)))" }),
        def("emboss", "Light", 0.4, { a in XeerpeChain { .emboss(depth: 1 + a * 4) } }, { ".emboss(depth: \(n(1 + $0 * 4)))" }),
        def("bevel", "Light", 0.6, { a in XeerpeChain { .bevel(.tilt, intensity: a) } }, { ".bevel(.tilt, intensity: \(n($0)))" }),
        def("inflate", "Light", 0.5, { a in XeerpeChain { .inflate(depth: 4 + a * 24) } }, { ".inflate(depth: \(n(4 + $0 * 24)))" }),
        def("brushed", "Light", 0.5, { a in XeerpeChain { .brushed(.tilt, intensity: a) } }, { ".brushed(.tilt, intensity: \(n($0)))" }),
        def("guilloche", "Light", 0.5, { a in XeerpeChain { .guilloche(.white, intensity: a) } }, { ".guilloche(.white, intensity: \(n($0)))" }),
        def("holoLines", "Light", 0.6, { a in XeerpeChain { .holoLines(.tilt, intensity: a) } }, { ".holoLines(.tilt, intensity: \(n($0)))" }),

        def("embers", "Overlay", 0.7, { a in XeerpeChain { .embers(a) } }, { ".embers(\(n($0)))" }),
        def("smoke", "Overlay", 0.6, { a in XeerpeChain { .smoke(a) } }, { ".smoke(\(n($0)))" }),
        def("dotTunnel", "Overlay", 0.5, { a in XeerpeChain { .dotTunnel(focus: .tilt, speed: 0.3 + a) } }, { ".dotTunnel(focus: .tilt, speed: \(n(0.3 + $0)))" }),
        def("voiceWave", "Overlay", 0.6, { a in XeerpeChain { .voiceWave(level: XeerpeValue.constant(a)) } }, { ".voiceWave(level: \(n($0)))" }),
        def("starfield", "Overlay", 0.4, { a in XeerpeChain { .starfield(speed: 0.2 + a * 2) } }, { ".starfield(speed: \(n(0.2 + $0 * 2)))" }),
        def("borderBeam", "Overlay", 0.5, { a in XeerpeChain { .borderBeam(speed: 0.3 + a * 1.5) } }, { ".borderBeam(speed: \(n(0.3 + $0 * 1.5)))" }),
        def("flowLines", "Overlay", 0.5, { a in XeerpeChain { .flowLines(lines: 6 + Int(a * 30)) } }, { ".flowLines(lines: \(6 + Int($0 * 30)))" }),
        def("reflection", "Overlay", 0.4, { a in XeerpeChain { .reflection(gap: 4, opacity: a) } }, { ".reflection(gap: 4, opacity: \(n($0)))" }),

        preset("gameBoy") { .gameBoy() },
        preset("vhs") { .vhs() },
        preset("crt") { .crt() },
        preset("comic") { .comic() },
        preset("risograph") { .risograph() },
        preset("film") { .film() },
        preset("polaroid") { .polaroid() },
        preset("cinematic") { .cinematic() },
        preset("holographic") { .holographic() },
        preset("linework") { .linework() },
        preset("fluted") { .fluted() },
        preset("toyCamera") { .toyCamera() },
        preset("sketchbook") { .sketchbook() },
        preset("noir") { .noir() },
        def("paper", "Preset", 0.6, { a in .paper(crumple: a) }, { ".paper(crumple: \(n($0)))" }),
    ]

    private static func look(_ name: String, _ from: String, _ subject: Subject, _ steps: (String, Double?)...) -> Look {
        Look(name: name, from: from, subject: subject, steps: steps.map { Step(atom($0.0)!, amount: $0.1) })
    }

    /// Looks rebuilt from studies on inspora.design, one effect per layer.
    static let looks: [Look] = [
        look("Platinum card", "platinum-visa-card", .metal, ("brushed", 0.6), ("guilloche", 0.4), ("emboss", 0.3), ("grain", 0.25), ("vignette", 0.3)),
        look("Dither card", "dither-and-ascii-card", .photo, ("acid", 1), ("colorDither", 0.3), ("scanlines", 0.4)),
        look("Card pack", "digital-card-packs", .card, ("holo", 0.8), ("sparkle", 0.6), ("glare", 0.4), ("bloom", 0.4)),
        look("Liquid metal", "iquid-metal", .orb, ("chrome", nil), ("bevel", 0.7), ("glow", 0.4)),
        look("Airport board", "airport-matrix-time", .title, ("pixelate", 0.25), ("halftone", 0.1), ("amber", 1), ("bloom", 0.35)),
        look("Elemental", "elemental-cards", .card, ("fire", 1), ("bloom", 0.5), ("embers", 0.8)),
        look("Postage stamp", "postage-stamps", .photo, ("duotone", 1), ("halftone", 0.15), ("grain", 0.3), ("crumple", 0.25)),
        look("Glass orb", "glass-circle-with-a-gradient", .orb, ("inflate", 0.6), ("pearl", 0.5), ("glow", 0.5)),
        look("Arcade", "dither-waves", .photo, ("pixelate", 0.3), ("chromatic", 0.3), ("scanlines", 0.6), ("bloom", 0.3)),
    ]
}

// MARK: Subjects

/// The thing the effects are stacked on, drawn in one Canvas so shaders that
/// sample around a pixel see a single layer.
@MainActor
func subject(_ s: Mix.Subject) -> some View {
    Group {
        switch s {
        case .photo: GeometryReader { photo(height: $0.size.height) }
        case .card, .metal:
            Canvas { c, size in
                let r = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: size.height * 0.1, style: .continuous)
                let colors: [Color] = s == .card
                    ? [Color(red: 0.95, green: 0.4, blue: 0.65), Color(red: 0.5, green: 0.35, blue: 0.95), Color(red: 0.3, green: 0.6, blue: 1)]
                    : [Color(white: 0.82), Color(white: 0.55), Color(white: 0.75)]
                c.fill(r, with: .linearGradient(Gradient(colors: colors), startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
                let u = size.height / 10
                c.fill(Path(roundedRect: CGRect(x: u, y: u * 3.6, width: u * 1.6, height: u * 1.2), cornerRadius: u * 0.25), with: .color(Color(red: 0.95, green: 0.82, blue: 0.5)))
                let ink: Color = s == .card ? .white : Color(white: 0.2)
                c.draw(Text(s == .card ? "xeerpe" : "PLATINUM").font(.system(size: u * 1.1, weight: .bold, design: .rounded)).foregroundStyle(ink),
                       at: CGPoint(x: u, y: u * 1.4), anchor: .leading)
                c.draw(Text("4021  ••••  ••••  9314").font(.system(size: u * 0.8, weight: .medium, design: .monospaced)).foregroundStyle(ink),
                       at: CGPoint(x: u, y: u * 7.2), anchor: .leading)
                c.draw(Text("D. ROSSI").font(.system(size: u * 0.6, weight: .semibold)).foregroundStyle(ink.opacity(0.8)),
                       at: CGPoint(x: u, y: u * 8.6), anchor: .leading)
            }
            .aspectRatio(1.586, contentMode: .fit)
        case .title:
            Canvas { c, size in
                c.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 18), with: .color(Color(white: 0.04)))
                let u = size.height / 10
                c.draw(Text("AMS  09:41").font(.system(size: u * 2.6, weight: .heavy, design: .monospaced)).foregroundStyle(.white),
                       at: CGPoint(x: size.width / 2, y: size.height * 0.42))
                c.draw(Text("GATE D7  ·  BOARDING").font(.system(size: u * 0.9, weight: .bold, design: .monospaced)).foregroundStyle(.white.opacity(0.7)),
                       at: CGPoint(x: size.width / 2, y: size.height * 0.72))
            }
        case .orb:
            // Clear around the sphere, so shape effects see a disc.
            Canvas { c, size in
                let d = min(size.width, size.height) * 0.62
                let r = CGRect(x: (size.width - d) / 2, y: (size.height - d) / 2, width: d, height: d)
                c.fill(Path(ellipseIn: r), with: .radialGradient(
                    Gradient(colors: [Color(red: 0.35, green: 0.5, blue: 1), Color(red: 0.1, green: 0.15, blue: 0.55), Color(red: 1, green: 0.6, blue: 0.35)]),
                    center: CGPoint(x: r.midX - d * 0.15, y: r.midY - d * 0.15), startRadius: 0, endRadius: d * 0.62))
            }
        }
    }
}

// MARK: Mixer

/// A subject, the steps stacked on it and the effects to add. Each step has
/// its main knob, can move up or down or go away; steps that draw the same
/// thing are marked.
@MainActor
struct Mixer: View {
    @State private var subjectKind: Mix.Subject
    @State private var steps: [Mix.Step]
    @State private var rng = Mix.Seeded(seed: 7)
    @State private var group = "Light"

    init(_ look: Mix.Look? = nil) {
        _subjectKind = State(initialValue: look?.subject ?? .card)
        _steps = State(initialValue: look?.steps ?? Mix.look("Card pack").steps)
    }

    var body: some View {
        let clashes = Mix.conflicts(steps)
        return HStack(alignment: .top, spacing: 22) {
            VStack(alignment: .leading, spacing: 14) {
                Picker("Subject", selection: $subjectKind) { ForEach(Mix.Subject.allCases) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented).labelsHidden()
                subject(subjectKind)
                    .xeerpe(Mix.chain(steps))
                    .frame(width: 440, height: 290)
                    .frame(maxWidth: .infinity)
                CodeView(Mix.code(steps))
            }
            .frame(width: 460)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Chain").font(.headline).foregroundStyle(.white)
                    Spacer()
                    Button("Shuffle") { withAnimation { steps = Mix.shuffle(using: &rng) } }.buttonStyle(PillButtonStyle())
                    Button("Clear") { withAnimation { steps = [] } }.buttonStyle(PillButtonStyle())
                }
                if steps.isEmpty {
                    Text("Add effects from below. They run top to bottom.").font(.callout).foregroundStyle(.white.opacity(0.45))
                        .frame(maxWidth: .infinity, minHeight: 60)
                }
                ForEach(Array(steps.enumerated()), id: \.element.id) { i, s in row(i, s, clash: clashes.first { $0.second == i }) }
                Divider().padding(.vertical, 4)
                Picker("Group", selection: $group) { ForEach(Mix.groups, id: \.self) { Text($0).tag($0) } }
                    .pickerStyle(.segmented).labelsHidden()
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 6)], spacing: 6) {
                    ForEach(Mix.atoms.filter { $0.group == group }) { a in
                        Button { withAnimation { steps.append(Mix.Step(a)) } } label: {
                            Text(a.id).font(.system(.caption, design: .monospaced)).frame(maxWidth: .infinity).padding(.vertical, 7)
                                .background(.white.opacity(0.08), in: Capsule())
                        }
                        .buttonStyle(.plain).foregroundStyle(.white)
                    }
                }
            }
        }
    }

    private func row(_ i: Int, _ s: Mix.Step, clash: Mix.Conflict?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Text("\(i + 1)").font(.caption.monospacedDigit()).foregroundStyle(.white.opacity(0.4)).frame(width: 14)
                Text(s.atom.id).font(.system(.callout, design: .monospaced)).foregroundStyle(clash == nil ? .white : .orange).frame(width: 104, alignment: .leading)
                if s.atom.tunable {
                    Slider(value: Binding(get: { s.amount }, set: { v in if let k = steps.firstIndex(where: { $0.id == s.id }) { steps[k].amount = v } }), in: 0...1)
                        .controlSize(.small)
                } else {
                    Spacer()
                }
                Button { move(i, -1) } label: { Image(systemName: "chevron.up") }.disabled(i == 0)
                Button { move(i, 1) } label: { Image(systemName: "chevron.down") }.disabled(i == steps.count - 1)
                Button { withAnimation { _ = steps.remove(at: i) } } label: { Image(systemName: "xmark") }
            }
            .buttonStyle(.borderless).foregroundStyle(.white.opacity(0.7))
            if let clash {
                Text("draws \(clash.property) like step \(clash.first + 1): both run, the last one shows")
                    .font(.caption2).foregroundStyle(.orange.opacity(0.85)).padding(.leading, 22)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
    }

    private func move(_ i: Int, _ by: Int) {
        withAnimation { steps.swapAt(i, i + by) }
    }
}

// MARK: Anatomy

/// A look taken apart: the bare subject, then one more effect per frame,
/// each frame's chain the one before plus a step.
@MainActor
struct Anatomy: View {
    let look: Mix.Look
    @State private var tweaking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(look.name).font(.system(.headline, design: .rounded)).foregroundStyle(.white)
                Text("after inspora.design/posts/\(look.from)").font(.caption).foregroundStyle(.white.opacity(0.4))
                Spacer()
                Button("Open in mixer") { tweaking = true }.buttonStyle(PillButtonStyle())
                    .popover(isPresented: $tweaking) { Mixer(look).padding(24).frame(width: 980).background(ink) }
            }
            HStack(alignment: .top, spacing: 10) {
                    ForEach(0...look.steps.count, id: \.self) { k in
                        VStack(alignment: .leading, spacing: 6) {
                            subject(look.subject)
                                .xeerpe(Mix.chain(Array(look.steps.prefix(k))))
                                .frame(width: 140, height: 92)
                            Text(k == 0 ? "view" : "+ " + look.steps[k - 1].atom.code(look.steps[k - 1].amount))
                                .font(.system(size: 10, design: .monospaced)).foregroundStyle(.white.opacity(k == look.steps.count ? 0.9 : 0.5))
                                .lineLimit(3).frame(width: 140, alignment: .leading)
                        }
                    }
            }
        }
    }
}

// MARK: Hybrids

/// Two looks crossed: the second laid over the first, dropping what the
/// first drew that the second draws too.
@MainActor
struct Hybrids: View {
    @State private var a = "Postage stamp"
    @State private var b = "Card pack"
    @State private var tweaking = false

    private func picker(_ title: String, _ value: Binding<String>) -> some View {
        Picker(title, selection: value) { ForEach(Mix.looks) { Text($0.name).tag($0.name) } }.frame(width: 220)
    }

    var body: some View {
        let first = Mix.look(a), second = Mix.look(b), h = Mix.hybrid(first, second)
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                picker("A", $a); Text("×").foregroundStyle(.white.opacity(0.5)); picker("B", $b)
                Spacer()
                Button("Open in mixer") { tweaking = true }.buttonStyle(PillButtonStyle())
                    .popover(isPresented: $tweaking) { Mixer(h).padding(24).frame(width: 980).background(ink) }
            }
            HStack(alignment: .top, spacing: 14) {
                ForEach([(first.name, first), (second.name + " on " + first.subject.rawValue.lowercased(), Mix.Look(name: second.name, from: "", subject: first.subject, steps: second.steps)), ("hybrid", h)], id: \.0) { title, l in
                    VStack(alignment: .leading, spacing: 6) {
                        subject(l.subject).xeerpe(Mix.chain(l.steps)).frame(width: 290, height: 190)
                        Text(title).font(.caption).foregroundStyle(.white.opacity(title == "hybrid" ? 0.9 : 0.5))
                    }
                }
            }
            CodeView(Mix.code(h.steps))
        }
    }
}

@MainActor
struct MixerSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Mixer", "Stack effects on a subject. Each step runs on what the steps above drew; reorder them and the look changes.")
            Mixer()
        }
    }
}

@MainActor
struct AnatomySection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Anatomy", "Looks from design studies, rebuilt one effect at a time. Open one in the mixer to change it.")
            // Lazy: only the looks near the screen are built.
            LazyVStack(alignment: .leading, spacing: 18) { ForEach(Mix.looks) { Anatomy(look: $0) } }
        }
    }
}

@MainActor
struct HybridsSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Hybrids", "Cross two looks: B is laid over A, and what both draw comes from B.")
            Hybrids()
        }
    }
}
#endif
