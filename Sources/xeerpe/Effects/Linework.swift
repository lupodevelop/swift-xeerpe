import SwiftUI

extension Xeerpe {
    /// The points of line `index` of `count` flowing lines across `size`,
    /// left edge to right edge, one every 6 points. Each line waves inside
    /// its own band of height / `count`, so lines never cross; the wave
    /// drifts with `time` (seconds).
    static func flowLine(_ index: Int, of count: Int, size: CGSize, time: Double) -> [CGPoint] {
        guard count > 0, size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return [] }
        let t = time.isFinite ? time.truncatingRemainder(dividingBy: 10_000) : 0
        let band = size.height / Double(count), k = Double(index)
        let base = band * (k + 0.5), amp = band * 0.42
        let steps = max(Int(size.width / 6), 2)
        return (0...steps).map { i in
            let u = Double(i) / Double(steps)
            let a = sin(u * 2 * .pi * 1.3 + t * 0.9 + k * 0.45) * 0.65 + sin(u * 2 * .pi * 2.7 - t * 0.6 + k * 0.8) * 0.35
            return CGPoint(x: u * size.width, y: base + amp * a)
        }
    }
}

extension XeerpeEffect {
    /// Holographic foil: fine rainbow rings around the light, bent into
    /// lobes, screened over the content so dark surfaces shine where they
    /// catch it. The rings sit `spacing` points apart and follow `light`
    /// (-1...1; `.tilt` follows the device or the pointer). `intensity`
    /// 0...1; 0 leaves the content alone. Not drawn on watchOS.
    public static func holoLines(_ light: XeerpeVector = .tilt, spacing: Double = 5, intensity: Double = 0.7) -> XeerpeEffect {
        #if os(watchOS)
        .passthrough("holoLines", claims: [.holoLines], inputs: light.inputs)
        #else
        let k = Xeerpe.clampUnit(intensity)
        let s = spacing.isFinite ? max(spacing, 1) : 5
        return .shader("holoLines", claims: [.holoLines], inputs: light.inputs) { ctx in
            .color(XeerpeShaders.library.xeerpeHoloLines(.boundingRect, .float2(light.value(in: ctx)), .float(s), .float(k)), enabled: k > 0)
        }
        #endif
    }

    /// Lines flowing across the view, drawn behind it: `lines` strokes
    /// `width` points thick, each waving inside its own band, so they never
    /// cross, and taking the next of `colors`. At `speed` 1 the waves drift
    /// slowly; 0 holds them still and schedules no frames. Still under
    /// Reduce Motion. Lines stay inside `shape`. Put it before a background
    /// fill (`liquid`) to draw the lines on top of that fill.
    public static func flowLines(_ colors: [Color] = [Color.white.opacity(0.35)], lines: Int = 18, speed: Double = 1, width: Double = 1,
                                 in shape: some Shape = Rectangle()) -> XeerpeEffect {
        let clip = AnyShape(shape)
        let palette = colors.isEmpty ? [Color.white.opacity(0.35)] : colors
        let n = min(max(lines, 1), 200)
        let v = speed.isFinite ? max(speed, 0) : 1
        let w = width.isFinite ? max(width, 0.25) : 1
        return XeerpeEffect(name: "flowLines", slot: .background, claims: [.flowLines], inputs: v == 0 ? [] : .time) { view, ctx in
            let t = ctx.reduceMotion ? 0 : ctx.time * v
            return AnyView(view.background {
                Canvas { c, size in
                    for k in 0..<n {
                        let pts = Xeerpe.flowLine(k, of: n, size: size, time: t)
                        guard let first = pts.first else { return }
                        var path = Path()
                        path.move(to: first)
                        for p in pts.dropFirst() { path.addLine(to: p) }
                        c.stroke(path, with: .color(palette[k % palette.count]), lineWidth: w)
                    }
                }
                .clipShape(clip)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            })
        }
    }

    /// Reeded glass: vertical ribs `width` points wide, each mirroring and
    /// stretching the content behind it like a fluted pane, with light
    /// middles and dark seams. `amount` 0...1; 0 leaves the content alone.
    /// Apply it to a background, not to text that must stay legible. Not
    /// drawn on watchOS.
    public static func reeded(_ amount: XeerpeValue = 1, width: Double = 14) -> XeerpeEffect {
        #if os(watchOS)
        .passthrough("reeded", claims: [.reeded], inputs: amount.inputs)
        #else
        let w = width.isFinite ? max(width, 2) : 14
        return .shader("reeded", claims: [.reeded], inputs: amount.inputs) { ctx in
            let a = Xeerpe.clampUnit(amount.value(in: ctx))
            return .layer(XeerpeShaders.library.xeerpeReeded(.boundingRect, .float(w), .float(a)), maxSampleOffset: .zero, enabled: a > 0)
        }
        #endif
    }

    /// Twists the content around its center: points within `radius` turn
    /// by up to `amount` radians, most in the middle and not at all at the
    /// radius. Negative turns the other way; 0 leaves the content alone.
    /// Not drawn on watchOS.
    public static func swirl(_ amount: XeerpeValue = 2, radius: Double = 120) -> XeerpeEffect {
        #if os(watchOS)
        .passthrough("swirl", claims: [.swirl], inputs: amount.inputs)
        #else
        let r = radius.isFinite ? max(radius, 1) : 120
        return .shader("swirl", claims: [.swirl], inputs: amount.inputs) { ctx in
            let raw = amount.value(in: ctx), a = raw.isFinite ? raw : 0
            return .layer(XeerpeShaders.library.xeerpeSwirl(.boundingRect, .float(a), .float(r)), maxSampleOffset: .zero, enabled: a != 0)
        }
        #endif
    }

    /// Breaks the content into tiles of `cell` points that shrink, fade and
    /// fall up to `distance` points as `progress` goes from 0 to 1; columns
    /// set off at slightly different times. 0 leaves the content alone, 1
    /// leaves nothing. Tiles are drawn only inside the view's frame: pad
    /// the view by `distance` at the bottom before the effect to watch them
    /// fall. To animate it, build it in `xeerpe(animating:)`, which follows
    /// `withAnimation` frame by frame. Not drawn on watchOS.
    public static func shatter(progress: XeerpeValue, cell: Double = 8, distance: Double = 80) -> XeerpeEffect {
        #if os(watchOS)
        .passthrough("shatter", claims: [.shatter], inputs: progress.inputs)
        #else
        let s = cell.isFinite ? max(cell, 2) : 8
        let d = Xeerpe.clampNonNegative(distance)
        return .shader("shatter", claims: [.shatter], inputs: progress.inputs) { ctx in
            let p = Xeerpe.clampUnit(progress.value(in: ctx))
            return .layer(XeerpeShaders.library.xeerpeShatter(.boundingRect, .float(p), .float(s), .float(d)),
                          maxSampleOffset: CGSize(width: 0, height: d), enabled: p > 0)
        }
        #endif
    }

    /// A reflection on a glossy floor: a mirrored copy of the view `gap`
    /// points below it, `opacity` 0...1 at the seam and fading out over
    /// `length` 0...1 of the view's height, blurred by `blur` points. It
    /// draws outside the view's frame and takes no space in the layout:
    /// leave room under the view. Draws the view twice.
    public static func reflection(gap: Double = 2, length: Double = 0.4, opacity: Double = 0.3, blur: Double = 1.5) -> XeerpeEffect {
        let g = gap.isFinite ? gap : 2
        let l = Xeerpe.clampUnit(length), o = Xeerpe.clampUnit(opacity)
        let b = Xeerpe.clampNonNegative(blur)
        return XeerpeEffect(name: "reflection", slot: .background, claims: [.reflection], inputs: []) { view, _ in
            guard o > 0, l > 0 else { return view }
            return AnyView(view.background {
                view
                    .mask(LinearGradient(stops: [.init(color: .clear, location: 1 - l), .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom))
                    .opacity(o)
                    .blur(radius: b)
                    .scaleEffect(x: 1, y: -1, anchor: .bottom)
                    .offset(y: g)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            })
        }
    }
}
