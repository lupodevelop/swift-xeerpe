import SwiftUI

/// The mark each cell of `XeerpeEffect.cells` is drawn as.
public enum XeerpeCellShape: Sendable, Hashable {
    /// A filled circle.
    case dot
    /// A circle outline.
    case ring
    /// A filled square.
    case square
    /// A square raised off the view: its side faces show below it and to
    /// its right, darker than its top.
    case block
    /// A mark picked by value in six steps, from a small dot through a
    /// plus, a ring, a hollow square and a ring around a dot to a filled
    /// square, always at full size. Reads like text made of shapes.
    case glyphs
}

/// What sets the size of each cell's mark.
public enum XeerpeCellScale: Sendable, Hashable {
    /// Bigger where the content is brighter: light on dark.
    case brightness
    /// Bigger where the content is darker: ink on paper.
    case darkness
    /// Every mark at full size.
    case full
}

/// The field `XeerpeEffect.flowField` draws lines along.
public enum XeerpeField: Sendable, Hashable {
    /// Spiral arms around `center`; `twist` is how tightly they wind, 0
    /// for straight spokes.
    case swirl(center: UnitPoint = .center, twist: Double = 0.35)
    /// The lines between two poles, one above `center` and one below it,
    /// `spread` apart from it as a share of the view's shorter side.
    case dipole(center: UnitPoint = .center, spread: Double = 0.3)
    /// Contours of soft noise drifting upward; `scale` is how many swells
    /// fit across the shorter side.
    case noise(scale: Double = 2.2)
}

extension XeerpeEffect {
    /// The content redrawn as a grid of marks, one per cell `size` points
    /// wide and `aspect` times as high: dots, rings, squares, raised blocks
    /// or glyphs, sized (or, for glyphs, picked) by `scale` and
    /// colored like the content at the cell's center, or through `palette`
    /// (darkest first, up to four colors) when one is given. `gap` 0...0.9
    /// is the share of the cell left between marks; `depth` 0...1 how far
    /// a block stands out, as a share of the cell. The rest of each cell
    /// shows `background`. A size of 1 or less leaves the content alone,
    /// so animating it up from 1 breaks the content into cells. Not drawn
    /// on watchOS.
    public static func cells(_ shape: XeerpeCellShape = .dot, size: XeerpeValue = 8, aspect: Double = 1, scale: XeerpeCellScale = .brightness,
                             palette: [Color] = [], gap: Double = 0.15, depth: Double = 0.5, background: Color = .clear) -> XeerpeEffect {
        #if os(watchOS)
        .passthrough("cells", claims: [.cells], inputs: size.inputs)
        #else
        let kind: Float = switch shape { case .dot: 0; case .ring: 1; case .square: 2; case .block: 3; case .glyphs: 4 }
        let tall = aspect.isFinite ? min(max(aspect, 0.25), 4) : 1
        let by: Float = switch scale { case .brightness: 0; case .darkness: 1; case .full: 2 }
        let pal = Array(palette.prefix(4)), c = pal + Array(repeating: Color.clear, count: 4 - pal.count)
        let g = gap.isFinite ? min(max(gap, 0), 0.9) : 0.15, d = depth.isFinite ? min(max(depth, 0), 1) : 0.5
        return .shader("cells", claims: [.cells], inputs: size.inputs) { ctx in
            let s = size.value(in: ctx)
            guard s.isFinite, s > 1 else { return nil }
            return .layer(XeerpeShaders.library.xeerpeCells(
                .boundingRect, .float2(CGPoint(x: s, y: s * tall)), .float(kind), .float(by), .float(g), .float(d), .color(background),
                .color(c[0]), .color(c[1]), .color(c[2]), .color(c[3]), .float(Float(pal.count))),
                maxSampleOffset: CGSize(width: s * 2, height: s * tall * 2))
        }
        #endif
    }

    /// Lines drawn along `field` behind the view, over `background`: `lines`
    /// of them, `width` points thick, taking `colors` in turn (up to four).
    /// `dash` below 1 cuts swirl and dipole lines into streaks that run
    /// along them, each line at its own phase, pace and length, fading
    /// toward the tail; `dash` is about the lit share. The noise field
    /// drifts instead. A high `twist` winds a swirl into near circles. `speed` 1 is the natural pace, 0 holds still and schedules
    /// no frames; still under Reduce Motion. Put `cells` after it to break
    /// the lines into dots or blocks. Not drawn on watchOS, where the view
    /// gets the plain background.
    public static func flowField(_ field: XeerpeField = .swirl(), colors: [Color] = [.white], lines: Int = 24, width: Double = 1.2,
                                 dash: Double = 1, speed: Double = 1, background: Color = .clear) -> XeerpeEffect {
        let moves = speed.isFinite && speed != 0
        return XeerpeEffect(name: "flowField", slot: .background, claims: [.backgroundFill], inputs: moves ? .time : []) { view, ctx in
            #if os(watchOS)
            return AnyView(view.background(background))
            #else
            let (kind, center, a): (Float, UnitPoint, Double) = switch field {
            case let .swirl(center, twist): (0, center, twist)
            case let .dipole(center, spread): (1, center, max(spread, 0.01))
            case let .noise(scale): (2, .center, max(scale, 0.1))
            }
            let ring = colors.isEmpty ? [Color.white] : Array(colors.prefix(4))
            let c = (0..<4).map { ring[$0 % ring.count] }
            let t = moves && !ctx.reduceMotion ? ctx.time * speed : 0
            let shader = XeerpeShaders.library.xeerpeFlowField(
                .boundingRect, .float(kind), .float2(CGPoint(x: center.x, y: center.y)), .float(a.isFinite ? a : 0),
                .float(Float(max(lines, 1))), .float(width.isFinite ? max(width, 0.1) : 1.2),
                .float(dash.isFinite ? min(max(dash, 0), 1) : 1), .float(t), .color(background),
                .color(c[0]), .color(c[1]), .color(c[2]), .color(c[3]), .float(Float(ring.count)))
            return AnyView(view.background(Rectangle().fill(Color.white).colorEffect(shader)))
            #endif
        }
    }
}
