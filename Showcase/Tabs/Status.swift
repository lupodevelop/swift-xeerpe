#if os(macOS)
import SwiftUI
import AppKit
import xeerpe

// Progress and state: loading, a job with phases, an upload whose
// preview sharpens as it arrives, a storage map, status orbs and a phone
// pairing with a car.
// Values that should glide between states go through small Animatable
// views, so withAnimation interpolates them and every frame renders the
// chain at the in-between value.

@MainActor
struct LoadingFeed: View {
    @State private var loaded: Set<Int> = []
    @State private var round = 0
    private let posts = [("Aurora over Tromsø", "aurora-dream"), ("Night market in Taipei", "neon-tokyo"),
                         ("Dunes at dawn", "dunes"), ("Glacier lagoon", "glacier")]

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible())], spacing: 14) {
                ForEach(Array(posts.enumerated()), id: \.offset) { i, p in
                    VStack(alignment: .leading, spacing: 8) {
                        Color.clear.frame(height: 90).xeerpe(XeerpeCatalog[p.1]!.style(in: RoundedRectangle(cornerRadius: 14)))
                        Text(p.0).font(.system(.subheadline, design: .rounded).weight(.semibold)).foregroundStyle(.white)
                        Text("2 h ago · 1.2k likes").font(.caption).foregroundStyle(.white.opacity(0.6))
                    }
                    .padding(10).background(RoundedRectangle(cornerRadius: 18).fill(.white.opacity(0.06)))
                    .xeerpe { .loading(!loaded.contains(i), reveal: .fluid(from: .topLeading)) }
                    .task(id: round) {
                        // Simulated network: each card arrives at its own time.
                        try? await Task.sleep(for: .seconds(1.2 + Double(i) * 0.45))
                        _ = withAnimation(.easeInOut(duration: 0.9)) { loaded.insert(i) }
                    }
                }
            }
            .frame(width: 420)
            VStack(alignment: .leading, spacing: 12) {
                heading("Lazy loading", "A skeleton with a moving light while loading, then the card pours in.")
                Button("Reload") { loaded = []; round += 1 }.buttonStyle(PillButtonStyle())
                CodeView("""
                card.xeerpe { .loading(isLoading, reveal: .fluid(from: .topLeading)) }

                withAnimation { isLoading = false }
                """)
            }
        }
    }
}

struct Export: Sendable { var count: Int; var bytes: Int }

@MainActor
struct ExportDemo: View {
    @State private var job = XeerpeJob<Export>()
    private let ids = ["gold", "aurora-dream", "synthwave", "glacier", "galaxy", "rose-gold",
                       "jungle", "neon-tokyo", "sunset", "holographic", "lava", "ocean"]
    private let tile = RoundedRectangle(cornerRadius: 12, style: .continuous)

    var body: some View {
        let done = job.value?.count ?? 0
        VStack(alignment: .leading, spacing: 14) {
            caption("Export", "Real work: each wallpaper is rendered to a 1024 px PNG. Tiles appear as they are written.")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(Array(ids.enumerated()), id: \.offset) { i, id in
                    Color.clear.frame(height: 56)
                        .xeerpe(XeerpeCatalog[id]!.style(in: tile))
                        .xeerpe { .reveal(.iris(from: .center), progress: i < done ? 1 : 0, glow: .white) }
                        .background(tile.fill(.white.opacity(0.05)))
                        .animation(.easeOut(duration: 0.6), value: done)
                }
            }
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.08))
                GeometryReader { g in
                    Color.clear.frame(width: max(g.size.width * job.progress, 0))
                        .xeerpe { .liquid(.ocean, speed: 1.4, in: Capsule()) }
                        .animation(.smooth, value: job.progress)
                }
                Text(label).font(.system(.caption, design: .rounded).weight(.semibold)).foregroundStyle(.white).padding(.horizontal, 12)
            }
            .frame(height: 28)
            .xeerpe { .feedback(.success, sound: .glass, on: .entered(.done, of: job)) }
            HStack {
                Button(job.phase == .pending || job.phase == .streaming ? "Cancel" : "Export 12 wallpapers") {
                    if job.phase == .pending || job.phase == .streaming { job.cancel() } else { start() }
                }
                .buttonStyle(PillButtonStyle())
                Spacer()
            }
            CodeView("""
            tile.xeerpe { .reveal(.iris(from: .center), progress: i < job.value?.count ?? 0 ? 1 : 0) }
            bar.frame(width: width * job.progress).xeerpe { .liquid(.ocean, in: Capsule()) }
            job.run { report in
                for (i, id) in ids.enumerated() { render(id); await report(Double(i + 1) / 12, Export(...)) }
            }
            """)
        }
    }

    private var label: String {
        let e = job.value ?? Export(count: 0, bytes: 0)
        switch job.phase {
        case .idle: return "Ready"
        case .done: return "Done · \(ByteCountFormatter.string(fromByteCount: Int64(e.bytes), countStyle: .file))"
        case .failed: return "Failed"
        default: return "\(e.count)/12 · \(ByteCountFormatter.string(fromByteCount: Int64(e.bytes), countStyle: .file))"
        }
    }

    private func start() {
        let ids = ids
        job.run { report in
            var e = Export(count: 0, bytes: 0)
            for id in ids {
                try Task.checkCancellation()
                let bytes = await MainActor.run { () -> Int in
                    let r = ImageRenderer(content: Color.clear.frame(width: 512, height: 512).xeerpe(XeerpeCatalog[id]!.style()))
                    r.scale = 2
                    guard let cg = r.cgImage else { return 0 }
                    return NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])?.count ?? 0
                }
                e.count += 1
                e.bytes += bytes
                await report(Double(e.count) / Double(ids.count), e)
                try await Task.sleep(for: .milliseconds(120))
            }
            return e
        }
    }
}

/// A photo preview that starts as large dithered blocks and sharpens to
/// the photo as `progress` reaches 1, over a segmented bar.
@MainActor
private struct UploadCard: View, Animatable {
    var progress: Double

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let cell = 1 + 15 * (1 - progress)
        let segments = 36, filled = Double(segments) * progress
        VStack(alignment: .leading, spacing: 12) {
            photo(height: 220)
                .xeerpe {
                    .pixelate(cell)
                    if progress < 1 { .colorDither(levels: 4, pixel: cell) }
                }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            HStack {
                Text("studio-shoot-04.jpg").font(.system(.body, design: .monospaced).weight(.semibold))
                Spacer()
                Text(progress < 1 ? "2.0 MB/s · \(Int((1 - progress) * 4) + 1) s left" : "Uploaded").foregroundStyle(.black.opacity(0.5))
            }
            Text(String(format: "%.1f of 8.4 MB", 8.4 * progress)).font(.callout).foregroundStyle(.black.opacity(0.5))
            HStack(spacing: 2) {
                ForEach(0..<segments, id: \.self) { i in
                    // The segment being filled shows how far it is by its opacity.
                    Rectangle().fill(.black.opacity(0.1 + 0.75 * min(max(filled - Double(i), 0), 1))).frame(height: 8)
                }
            }
        }
        .foregroundStyle(.black)
        .padding(16)
        .frame(width: 440)
        .background(.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

@MainActor
struct UploadPreview: View {
    @State private var progress = snapshotProgress ?? 0

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Upload", "The preview arrives in big dithered blocks that shrink to the photo as the upload goes. Press Upload.")
            HStack(alignment: .top, spacing: 28) {
                UploadCard(progress: progress)
                VStack(alignment: .leading, spacing: 14) {
                    Button(progress > 0 ? "Again" : "Upload") {
                        progress = 0
                        withAnimation(.linear(duration: 4)) { progress = 1 }
                    }
                    .buttonStyle(PillButtonStyle())
                    CodeView("""
                    let cell = 1 + 15 * (1 - progress)
                    photo.xeerpe {
                        .pixelate(cell)
                        if progress < 1 { .colorDither(levels: 4, pixel: cell) }
                    }
                    """)
                }
            }
        }
    }
}

/// What fills a disk, one block a gigabyte, in the order categories are listed.
enum StorageMap {
    struct Category: Identifiable {
        let id: String
        let size: Int
        let color: Color
        let clearable: Bool
    }

    static let categories = [
        Category(id: "Apps", size: 62, color: Color(red: 0.35, green: 0.55, blue: 1), clearable: false),
        Category(id: "Photos", size: 48, color: Color(red: 1, green: 0.55, blue: 0.3), clearable: false),
        Category(id: "System", size: 30, color: Color(white: 0.55), clearable: false),
        Category(id: "Caches", size: 26, color: Color(red: 0.75, green: 0.45, blue: 1), clearable: true),
        Category(id: "Trash", size: 18, color: Color(red: 1, green: 0.35, blue: 0.45), clearable: true),
    ]
    static let capacity = 256

    /// The index in `sizes` of the category each block belongs to, filled
    /// in order; nil for free blocks. At most `capacity` blocks.
    static func blocks(_ sizes: [Int], capacity: Int) -> [Int?] {
        var out: [Int?] = []
        for (i, s) in sizes.enumerated() { out += Array(repeating: i, count: max(s, 0)) }
        out = Array(out.prefix(max(capacity, 0)))
        return out + Array(repeating: nil, count: max(capacity - out.count, 0))
    }
}

/// A storage cleaner: the disk as a grid of blocks colored by what fills
/// them. The pointer on a block or a legend row picks out its category;
/// clearing caches or the trash dissolves their blocks and the used total
/// counts down.
@MainActor
struct StorageScanner: View {
    @State private var left = StorageMap.categories.map { _ in 1.0 }
    @State private var focus: Int?
    private let columns = 32, cell: CGFloat = 22, gap: CGFloat = 4
    private let map = StorageMap.blocks(StorageMap.categories.map(\.size), capacity: StorageMap.capacity)

    private var used: Int {
        zip(StorageMap.categories, left).reduce(0) { $0 + Int((Double($1.0.size) * $1.1).rounded()) }
    }

    private func origin(_ i: Int) -> CGPoint {
        CGPoint(x: CGFloat(i % columns) * (cell + gap), y: CGFloat(i / columns) * (cell + gap))
    }

    /// The blocks of category `k`, as one layer, so it dissolves as a whole.
    private func layer(_ k: Int?) -> some View {
        Canvas { c, _ in
            for (i, owner) in map.enumerated() where owner == k {
                let r = CGRect(origin: origin(i), size: CGSize(width: cell, height: cell))
                if let k {
                    c.fill(Path(roundedRect: r, cornerRadius: 5), with: .color(StorageMap.categories[k].color))
                } else {
                    c.stroke(Path(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 5), with: .color(.white.opacity(0.12)))
                }
            }
        }
    }

    private var grid: some View {
        let rows = (StorageMap.capacity + columns - 1) / columns
        return ZStack {
            // Every block is outlined underneath, so cleared ones read as free.
            Canvas { c, _ in
                for i in 0..<StorageMap.capacity {
                    c.stroke(Path(roundedRect: CGRect(origin: origin(i), size: CGSize(width: cell, height: cell)).insetBy(dx: 0.5, dy: 0.5), cornerRadius: 5),
                             with: .color(.white.opacity(0.12)))
                }
            }
            ForEach(StorageMap.categories.indices, id: \.self) { k in
                layer(k)
                    .opacity(focus == nil || focus == k ? 1 : 0.25)
                    .xeerpe { .reveal(.dust(angle: 90, grain: 0.8), progress: .binding($left[k]), glow: StorageMap.categories[k].color) }
            }
        }
        .frame(width: CGFloat(columns) * (cell + gap) - gap, height: CGFloat(rows) * (cell + gap) - gap)
        .onContinuousHover { phase in
            switch phase {
            case .active(let p):
                let col = Int(p.x / (cell + gap)), row = Int(p.y / (cell + gap))
                let i = row * columns + col
                focus = col < columns && map.indices.contains(i) ? map[i].flatMap { left[$0] > 0.5 ? $0 : nil } : nil
            case .ended: focus = nil
            }
        }
        .animation(.easeOut(duration: 0.2), value: focus)
    }

    private func clear(_ k: Int) {
        withAnimation(.easeInOut(duration: 1.6)) { left[k] = 0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Storage", "Each block is a gigabyte. Point at a block or a row to pick out its category; clear the caches or empty the trash and their blocks dissolve.")
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(used)").font(.system(size: 44, weight: .semibold, design: .rounded)).monospacedDigit()
                        .contentTransition(.numericText(value: Double(used)))
                    Text("of \(StorageMap.capacity) GB used").foregroundStyle(.white.opacity(0.55))
                    Spacer()
                    Button("Reset") { withAnimation(.easeInOut(duration: 1)) { left = left.map { _ in 1 } } }.buttonStyle(PillButtonStyle())
                }
                .foregroundStyle(.white)
                grid
                HStack(spacing: 10) {
                    ForEach(StorageMap.categories.indices, id: \.self) { k in
                        let c = StorageMap.categories[k]
                        HStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 3).fill(c.color).frame(width: 12, height: 12)
                            Text(c.id).foregroundStyle(.white)
                            Text("\(Int((Double(c.size) * left[k]).rounded())) GB").foregroundStyle(.white.opacity(0.5)).monospacedDigit()
                            if c.clearable {
                                Button(c.id == "Trash" ? "Empty" : "Clear") { clear(k) }
                                    .buttonStyle(PillButtonStyle()).disabled(left[k] < 0.5)
                            }
                        }
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(.white.opacity(focus == k ? 0.12 : 0.05), in: Capsule())
                        .onHover { focus = $0 ? k : nil }
                    }
                }
                .font(.callout)
            }
            .padding(24)
            .background(Color(white: 0.04), in: tile)
            CodeView("""
            blocks(of: category).xeerpe {
                .reveal(.dust(angle: 90, grain: 0.8), progress: .binding($left[k]), glow: category.color)
            }
            withAnimation(.easeInOut(duration: 1.6)) { left[k] = 0 }
            """)
        }
    }
}

/// A dotted sphere whose shading, ripple and hem glide when they change.
@MainActor
struct DotOrb: View, Animatable {
    var shade: Double, ripple: Double, drape: Double

    nonisolated var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { AnimatablePair(shade, AnimatablePair(ripple, drape)) }
        set { shade = newValue.first; ripple = newValue.second.first; drape = newValue.second.second }
    }

    var body: some View {
        Color.clear.xeerpe { .dotSphere(count: 1100, shade: shade, ripple: ripple, drape: drape) }
    }
}

/// Three orbs for one status, each telling it with a different move.
@MainActor
struct StatusOrbs: View {
    private enum Status: String, CaseIterable { case idle = "Idle", searching = "Searching", done = "Done" }
    @State private var status = Status.idle

    private func values(_ orb: Int) -> (Double, Double, Double) {
        switch (orb, status) {
        case (0, .idle): (0.3, 0, 0)
        case (0, .searching): (0.55, 0, 0)
        case (1, .idle): (0.15, 0.15, 0)
        case (1, .searching): (0.15, 1, 0)
        case (2, .idle): (0.15, 0, 0.6)
        case (2, .searching): (0.15, 0.3, 1)
        default: (0, 0, 0)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Status orbs", "Three dotted spheres for idle, searching and done: the moon's light turns, the ripple swells, the drape lifts its hem. Click to move to the next state.")
            VStack(spacing: 22) {
                HStack(spacing: 40) {
                    ForEach(0..<3) { i in
                        let v = values(i)
                        VStack(spacing: 14) {
                            DotOrb(shade: v.0, ripple: v.1, drape: v.2).frame(width: 150, height: 150)
                            Text(["Moon", "Ripple", "Drape"][i]).font(.callout).foregroundStyle(.white.opacity(0.45))
                        }
                    }
                }
                Text(status.rawValue).font(.system(.title2, design: .rounded).weight(.medium)).foregroundStyle(.white)
                    .contentTransition(.opacity)
            }
            .frame(maxWidth: .infinity)
            .padding(28)
            .background(Color(white: 0.06), in: tile)
            .contentShape(tile)
            .onTapGesture {
                let all = Status.allCases
                withAnimation(.easeInOut(duration: 1.2)) { status = all[(all.firstIndex(of: status)! + 1) % all.count] }
            }
            CodeView("""
            Color.clear.xeerpe {
                .dotSphere(count: 1100, shade: shade, ripple: ripple, drape: drape)
            }
            """)
        }
    }
}

/// A phone looking for a car key: a tunnel of dots whose far end follows
/// the pointer, turning green and slowing down once paired.
@MainActor
struct PairingTunnel: View {
    @State private var paired = false
    private let searching: [Color] = [Color(red: 1, green: 0.35, blue: 0.55), Color(red: 0.55, green: 0.45, blue: 1), Color(red: 0.4, green: 0.75, blue: 1)]
    private let found: [Color] = [Color(red: 0.35, green: 1, blue: 0.6), Color(red: 0.6, green: 1, blue: 0.85)]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Pairing", "A tunnel of dots draws the eye into the phone; its far end follows the pointer. Tap to pair.")
            HStack(alignment: .top, spacing: 28) {
                RoundedRectangle(cornerRadius: 40, style: .continuous).fill(.black)
                    .xeerpe { .dotTunnel(colors: paired ? found : searching, focus: .tilt, speed: paired ? 0.4 : 1) }
                    .clipShape(RoundedRectangle(cornerRadius: 40, style: .continuous))
                    .overlay {
                        VStack(spacing: 8) {
                            Image(systemName: paired ? "checkmark" : "car.side.fill").font(.system(size: 26, weight: .semibold))
                                .contentTransition(.symbolEffect(.replace))
                            Text(paired ? "Car paired" : "Hold near your car").font(.system(.headline, design: .rounded))
                            Text(paired ? "Your phone is now a key" : "Looking for the reader…").font(.caption).opacity(0.6)
                        }
                        .foregroundStyle(.white)
                        .padding(.vertical, 18).padding(.horizontal, 22)
                        .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 18))
                    }
                    .frame(width: 260, height: 460)
                    .overlay(RoundedRectangle(cornerRadius: 40, style: .continuous).stroke(.white.opacity(0.12)))
                .contentShape(Rectangle())
                .onTapGesture { withAnimation { paired.toggle() } }
                CodeView("""
                screen.xeerpe {
                    .dotTunnel(colors: paired ? found : searching,
                               focus: .tilt,
                               speed: paired ? 0.4 : 1)
                }
                """)
            }
        }
    }
}
/// An assistant's loader: one dotted orb whose look follows the state
/// picked in the segmented control.
struct ThinkingOrb: View {
    private let states = ["Idle", "Thinking", "Building", "Done"]
    @State private var state = 1
    @State private var shade = 0.0
    @State private var ripple = 1.0
    @State private var drape = 0.0
    @State private var core = 0.0

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Thinking orb", "Switch the state: the orb's dots ripple while it thinks, drape while it builds, and fill into a solid red core when it is done. The three values animate together.")
            HStack(alignment: .top, spacing: 28) {
                VStack(spacing: 22) {
                    Text(state == 3 ? "DONE" : states[state].uppercased() + "…").font(.system(.caption, design: .monospaced)).foregroundStyle(.white.opacity(0.5))
                    ZStack {
                        Circle().fill(RadialGradient(colors: [Color(red: 1, green: 0.25, blue: 0.2), Color(red: 1, green: 0.55, blue: 0.4).opacity(0)], center: .center, startRadius: 4, endRadius: 70))
                            .frame(width: 150, height: 150)
                            .scaleEffect(0.3 + 0.7 * core).opacity(core)
                        Color.clear.frame(width: 190, height: 190)
                            .xeerpe(animating: AnimatablePair(AnimatablePair(shade, ripple), drape)) { v in
                                .dotSphere(Color(red: 0.95, green: 0.35, blue: 0.3), count: 700, shade: v.first.first, ripple: v.first.second, drape: v.second)
                                .glow(Color(red: 1, green: 0.5, blue: 0.35), radius: 10)
                            }
                    }
                    Picker("", selection: $state) { ForEach(states.indices, id: \.self) { Text(states[$0]).tag($0) } }
                        .pickerStyle(.segmented).frame(width: 300)
                        .onChange(of: state) { _, s in
                            withAnimation(.easeInOut(duration: 0.8)) {
                                ripple = s == 1 ? 1 : 0
                                drape = s == 2 ? 1 : 0
                                shade = s == 3 ? 1 : 0
                                core = s == 3 ? 1 : 0
                            }
                        }
                }
                .padding(24)
                .frame(width: 400)
                .background(Color(white: 0.05), in: panel)
                .overlay(panel.stroke(.white.opacity(0.08)))
                CodeView("""
                orb.xeerpe(animating: AnimatablePair(AnimatablePair(shade, ripple), drape)) { v in
                    .dotSphere(.red, shade: v.first.first,
                               ripple: v.first.second, drape: v.second)
                    .glow(.orange, radius: 10)
                }
                """)
            }
        }
    }
}
#endif
