import SwiftUI

/// A path flattened into straight segments, measured so a point can be
/// found at any fraction of its length. Curves become 16 segments each;
/// subpaths are measured one after the other, never joined.
struct XeerpePolyline {
    private var starts: [CGPoint] = []
    private var ends: [CGPoint] = []
    /// Length of the path before each segment.
    private var before: [Double] = []
    private(set) var length = 0.0

    init(_ path: Path) {
        var first = CGPoint.zero, last = CGPoint.zero
        func add(_ p: CGPoint) {
            let d = hypot(p.x - last.x, p.y - last.y)
            if d > 0 { starts.append(last); ends.append(p); before.append(length); length += d }
            last = p
        }
        func curve(_ n: Int, _ at: (Double) -> CGPoint) { for i in 1...n { add(at(Double(i) / Double(n))) } }
        path.forEach { e in
            switch e {
            case .move(let p): first = p; last = p
            case .line(let p): add(p)
            case .quadCurve(let p, let c):
                let a = last
                curve(16) { t in
                    let u = 1 - t
                    return CGPoint(x: u * u * a.x + 2 * u * t * c.x + t * t * p.x, y: u * u * a.y + 2 * u * t * c.y + t * t * p.y)
                }
            case .curve(let p, let c1, let c2):
                let a = last
                curve(16) { t in
                    let u = 1 - t
                    let x = u * u * u * a.x + 3 * u * u * t * c1.x + 3 * u * t * t * c2.x + t * t * t * p.x
                    let y = u * u * u * a.y + 3 * u * u * t * c1.y + 3 * u * t * t * c2.y + t * t * t * p.y
                    return CGPoint(x: x, y: y)
                }
            case .closeSubpath: add(first)
            }
        }
    }

    /// The point at fraction `f` of the length; `f` wraps around, and a
    /// non-finite one counts as 0. An empty path gives the origin.
    func point(at f: Double) -> CGPoint {
        guard length > 0 else { return .zero }
        let w = f.isFinite ? f - f.rounded(.down) : 0
        let d = w * length
        var lo = 0, hi = before.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if before[mid] <= d { lo = mid } else { hi = mid - 1 }
        }
        let a = starts[lo], b = ends[lo]
        let seg = hypot(b.x - a.x, b.y - a.y)
        let t = min(max((d - before[lo]) / seg, 0), 1)
        return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }
}

/// Keeps the flattened outline for the size it was made at, so it is
/// measured again only when the view changes size.
private final class XeerpePolylineCache: @unchecked Sendable {
    private var size: CGSize?
    private var line = XeerpePolyline(Path())

    func line(for shape: AnyShape, in size: CGSize) -> XeerpePolyline {
        if size != self.size { line = XeerpePolyline(shape.path(in: CGRect(origin: .zero, size: size))); self.size = size }
        return line
    }
}

extension XeerpeEffect {
    /// Particles streaming along the outline of `shape`, each with a short
    /// fading tail, like light running through a circuit or sap up a stem.
    /// Any shape works, open paths too: a logo, a leaf, a line between two
    /// cards. `speed` is in points a second; every particle varies it a
    /// little. `size` is the head's radius. Drawn over the view in
    /// `colors`, taking no touches; still under Reduce Motion.
    public static func trail(along shape: some Shape, colors: [Color] = [.cyan, .mint, .white], count: Int = 24,
                             size: Double = 1.5, tail: Double = 28, speed: Double = 60) -> XeerpeEffect {
        let outline = AnyShape(shape), cache = XeerpePolylineCache()
        let palette = colors.isEmpty ? [Color.white] : colors
        let n = min(max(count, 0), 2000), r = size.isFinite ? max(size, 0.25) : 1.5
        let reach = tail.isFinite ? max(tail, 0) : 0, v = speed.isFinite ? speed : 0
        return XeerpeEffect(name: "trail", slot: .overlay, claims: [.trail], inputs: v == 0 ? [] : .time) { view, ctx in
            let t = ctx.reduceMotion ? 0 : ctx.time
            return AnyView(view.overlay {
                Canvas { c, sz in
                    let line = cache.line(for: outline, in: sz)
                    guard line.length > 0 else { return }
                    c.blendMode = .plusLighter
                    var batch = XeerpeParticleBatch()
                    let dots = 6
                    for i in 0..<n {
                        let head = Xeerpe.unit(i, 11) + t * v * (0.7 + 0.6 * Xeerpe.unit(i, 12)) / line.length
                        for k in 0..<dots {
                            let back = Double(k) / Double(dots)
                            let p = line.point(at: head - back * reach / line.length)
                            batch.add(dot: p, radius: r * (1 - 0.7 * back), color: i, alpha: 1 - back)
                        }
                    }
                    batch.draw(in: &c, palette: palette)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            })
        }
    }
}
