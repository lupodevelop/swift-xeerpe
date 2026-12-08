import SwiftUI

extension XeerpeEffect {
    /// Crisper detail: each pixel pushed away from the mean of its
    /// neighbours by `amount` (0.5 is subtle, 2 is strong). 0 or less leaves
    /// the content alone. Not drawn on watchOS.
    public static func sharpen(_ amount: XeerpeValue = 0.8) -> XeerpeEffect {
        #if os(watchOS)
        .passthrough("sharpen", claims: [.sharpen], inputs: amount.inputs)
        #else
        .shader("sharpen", claims: [.sharpen], inputs: amount.inputs) { ctx in
            let a = Xeerpe.clampNonNegative(amount.value(in: ctx))
            return .layer(XeerpeShaders.library.xeerpeSharpen(.boundingRect, .float(a)), maxSampleOffset: .zero, enabled: a > 0)
        }
        #endif
    }

    /// A pencil drawing: `ink` where brightness or the outline changes,
    /// `paper` where the content is flat. `strength` scales how dark a soft
    /// edge gets. Not drawn on watchOS.
    public static func sketch(ink: Color = Color(white: 0.15), paper: Color = Color(white: 0.96), strength: Double = 1.5) -> XeerpeEffect {
        #if os(watchOS)
        .passthrough("sketch", claims: [.sketch])
        #else
        let k = strength.isFinite ? max(strength, 0) : 1.5
        return .shader("sketch", claims: [.sketch]) { _ in
            .layer(XeerpeShaders.library.xeerpeSketch(.boundingRect, .color(ink), .color(paper), .float(k)), maxSampleOffset: .zero)
        }
        #endif
    }

    /// A kaleidoscope around the view's center: `segments` mirrored wedges,
    /// the first pointing along `angle` degrees (0 is to the right), so a
    /// signal such as `.tilt.x.mapped(to: -40, 40)` turns it. Fewer than 2
    /// segments leaves the content alone. Not drawn on watchOS.
    public static func kaleidoscope(segments: Int = 6, angle: XeerpeValue = 0) -> XeerpeEffect {
        #if os(watchOS)
        .passthrough("kaleidoscope", claims: [.kaleidoscope], inputs: angle.inputs)
        #else
        .shader("kaleidoscope", claims: [.kaleidoscope], inputs: angle.inputs) { ctx in
            let a = angle.value(in: ctx)
            return .layer(XeerpeShaders.library.xeerpeKaleidoscope(.boundingRect, .float(Float(max(segments, 1))),
                                                                  .float(Float((a.isFinite ? a : 0) * .pi / 180))),
                          maxSampleOffset: .zero, enabled: segments >= 2)
        }
        #endif
    }

    /// Chromatic aberration, like a cheap lens: red and blue split apart
    /// toward the edges, by up to `amount` points at the border, none at the
    /// center. 0 leaves the content alone. Not drawn on watchOS.
    public static func chromatic(_ amount: XeerpeValue = 4) -> XeerpeEffect {
        #if os(watchOS)
        .passthrough("chromatic", claims: [.chromatic], inputs: amount.inputs)
        #else
        .shader("chromatic", claims: [.chromatic], inputs: amount.inputs) { ctx in
            let a = Xeerpe.clampNonNegative(amount.value(in: ctx))
            return .layer(XeerpeShaders.library.xeerpeChromatic(.boundingRect, .float(a)), maxSampleOffset: .zero, enabled: a > 0)
        }
        #endif
    }
}

extension XeerpeEffect {
    /// Ordered dither in color: each channel drops to `levels` steps (2 is
    /// eight flat colors) with a 4x4 pattern between them, in cells of
    /// `pixel` points. `amount` 0...1 blends from the content to the
    /// dither; 0 leaves the content alone. Pair it with a `pixelate` of the
    /// same size for a low-resolution preview. Not drawn on watchOS.
    public static func colorDither(levels: Int = 4, pixel: XeerpeValue = 1, amount: XeerpeValue = 1) -> XeerpeEffect {
        #if os(watchOS)
        .passthrough("colorDither", claims: [.dither], inputs: pixel.inputs.union(amount.inputs))
        #else
        let n = Float(max(levels, 2))
        return .shader("colorDither", claims: [.dither], inputs: pixel.inputs.union(amount.inputs)) { ctx in
            let p = pixel.value(in: ctx), a = Xeerpe.clampUnit(amount.value(in: ctx))
            return .color(XeerpeShaders.library.xeerpeColorDither(.boundingRect, .float(n), .float(p.isFinite ? max(p, 1) : 1), .float(a)),
                          enabled: a > 0)
        }
        #endif
    }

    /// A band of soft blur and rainbow fringe sweeping across the content as
    /// `progress` goes from 0 to 1, lit with `tint`: the look of a state
    /// changing, such as a payment going from sending to sent. `angle` in
    /// degrees (0 left to right), `width` the band as a share of the sweep,
    /// `amount` how far colors split at its middle, in points. At 0 and 1
    /// the content is left alone. Not drawn on watchOS.
    public static func fringeWave(progress: XeerpeValue, angle: Double = 0, width: Double = 0.18, amount: Double = 10,
                                  tint: Color = Color(red: 0.4, green: 1, blue: 0.65)) -> XeerpeEffect {
        #if os(watchOS)
        .passthrough("fringeWave", claims: [.fringeWave], inputs: progress.inputs)
        #else
        let a = amount.isFinite ? max(amount, 0) : 10, w = width.isFinite ? max(width, 0.01) : 0.18
        let rad = Float((angle.isFinite ? angle : 0) * .pi / 180)
        return .shader("fringeWave", claims: [.fringeWave], inputs: progress.inputs) { ctx in
            let p = progress.value(in: ctx)
            return .layer(XeerpeShaders.library.xeerpeFringeWave(.boundingRect, .float(Float(p.isFinite ? p : 0)), .float(rad), .float(Float(w)),
                                                                .float(Float(a)), .color(tint)),
                          maxSampleOffset: .zero, enabled: p > 0 && p < 1)
        }
        #endif
    }
}

extension XeerpeEffect {
    /// Crumpled paper: the content cut into facets about `cell` points
    /// wide, each tilted and shaded its own way, with darker creases
    /// between them. `amount` 0...1 is how crumpled; animate it to 0 and the
    /// paper smooths out. The light comes from the top-left and moves with
    /// `light`; `seed` picks another crumpling. 0 leaves the content alone.
    /// Not drawn on watchOS.
    public static func crumple(_ amount: XeerpeValue = 1, cell: Double = 34, light: XeerpeVector = .constant(.zero), seed: Double = 0) -> XeerpeEffect {
        let inputs = amount.inputs.union(light.inputs)
        #if os(watchOS)
        return .passthrough("crumple", claims: [.crumple], inputs: inputs)
        #else
        let c = cell.isFinite ? max(cell, 4) : 34, sd = Float(seed.isFinite ? seed : 0)
        return .shader("crumple", claims: [.crumple], inputs: inputs) { ctx in
            let a = Xeerpe.clampUnit(amount.value(in: ctx))
            return .layer(XeerpeShaders.library.xeerpeCrumple(.boundingRect, .float(Float(a)), .float(Float(c)), .float2(light.value(in: ctx)), .float(sd)),
                          maxSampleOffset: .zero, enabled: a > 0)
        }
        #endif
    }
}
