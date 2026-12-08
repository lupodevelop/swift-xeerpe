import SwiftUI

extension Xeerpe {
    struct TunnelDot {
        var position: CGPoint
        var radius: Double
        /// 0...1, how much of the travelling band lights this dot.
        var glow: Double
        /// 0 at the mouth, growing inward.
        var ring: Int
    }

    /// The pass the band is on: each pass from the mouth to the far end
    /// takes 2 s at `speed` 1, and each takes the next color.
    static func tunnelPass(time: Double, speed: Double) -> Int {
        let u = time * speed / 2
        guard u.isFinite, u > 0 else { return 0 }
        return Int(min(u, 1e9))
    }

    /// The ring the band of light is on, from -1 (before the mouth) to
    /// `rings` + 1 (past the far end), fractional between rings.
    static func tunnelBand(rings: Int, time: Double, speed: Double) -> Double {
        let u = time * speed / 2
        guard u.isFinite else { return -1 }
        let phase = u.truncatingRemainder(dividingBy: 1)
        return (phase < 0 ? phase + 1 : phase) * Double(rings + 2) - 1
    }

    /// The dots of a tunnel of `rings` rounded rectangles seen from its
    /// mouth, which fills `size`. Each ring is the same share smaller than
    /// the one before, down to 0.16 of the mouth, so the gaps between rings
    /// shrink with the dots and the tunnel reads as one dotted grid seen in
    /// depth. Every ring is the mouth's outline scaled about its own center,
    /// so it has as many dots. The far end leans toward `focus` (-1...1 on
    /// each axis); the mouth stays put. The band of light sits on ring
    /// `band` (see `tunnelBand`).
    static func tunnelDots(rings: Int, size: CGSize, band: Double, focus: CGPoint) -> [TunnelDot] {
        let n = min(rings, 200)
        guard n > 0, size.width.isFinite, size.height.isFinite, size.width > 2, size.height > 2 else { return [] }
        func axis(_ a: Double) -> Double { a.isNaN ? 0 : min(max(a, -1), 1) }
        let f = CGPoint(x: axis(focus.x), y: axis(focus.y))
        let b = band.isFinite ? band : -1

        let spacing0 = min(size.width, size.height) / 28
        let r0 = spacing0 * 0.22
        let margin = spacing0 * 0.4 + r0
        let w0 = size.width - 2 * margin, h0 = size.height - 2 * margin
        let corner0 = min(w0, h0) * 0.22
        let perimeter0 = 2 * (w0 + h0 - 4 * corner0) + 2 * .pi * corner0
        let count = max(Int(perimeter0 / spacing0), 8)
        // The mouth's outline around the origin; every ring scales it.
        let mouth = CGRect(x: -w0 / 2, y: -h0 / 2, width: w0, height: h0)
        let outline = (0..<count).map { roundedRectPoint(mouth, corner: corner0, at: Double($0) / Double(count)) }

        var out: [TunnelDot] = []
        out.reserveCapacity(n * count)
        for k in 0..<n {
            let s = n == 1 ? 1 : pow(0.16, Double(k) / Double(n - 1))
            let c = CGPoint(x: size.width / 2 + f.x * w0 * 0.35 * (1 - s), y: size.height / 2 + f.y * h0 * 0.35 * (1 - s))
            let d = (Double(k) - b) / 1.2
            let glow = exp(-d * d)
            for p in outline {
                out.append(TunnelDot(position: CGPoint(x: c.x + p.x * s, y: c.y + p.y * s), radius: r0 * s, glow: glow, ring: k))
            }
        }
        return out
    }

    /// The point a share `at` (0...1) of the way around the outline of
    /// `rect` with rounded corners, starting at the top-left end of the
    /// top edge and going clockwise: top, corner, right, corner, bottom,
    /// corner, left, corner.
    static func roundedRectPoint(_ rect: CGRect, corner: Double, at: Double) -> CGPoint {
        let r = min(corner, rect.width / 2, rect.height / 2)
        let sw = rect.width - 2 * r, sh = rect.height - 2 * r, arc = .pi / 2 * r
        var d = at * (2 * (sw + sh) + 4 * arc)
        for segment in 0..<8 {
            let length = segment % 2 == 1 ? arc : segment % 4 == 0 ? sw : sh
            if d <= length {
                let q = d / max(r, 1e-9)
                switch segment {
                case 0: return CGPoint(x: rect.minX + r + d, y: rect.minY)
                case 1: return CGPoint(x: rect.maxX - r + r * sin(q), y: rect.minY + r - r * cos(q))
                case 2: return CGPoint(x: rect.maxX, y: rect.minY + r + d)
                case 3: return CGPoint(x: rect.maxX - r + r * cos(q), y: rect.maxY - r + r * sin(q))
                case 4: return CGPoint(x: rect.maxX - r - d, y: rect.maxY)
                case 5: return CGPoint(x: rect.minX + r - r * sin(q), y: rect.maxY - r + r * cos(q))
                case 6: return CGPoint(x: rect.minX, y: rect.maxY - r - d)
                default: return CGPoint(x: rect.minX + r - r * cos(q), y: rect.minY + r - r * sin(q))
                }
            }
            d -= length
        }
        return CGPoint(x: rect.minX + r, y: rect.minY)
    }
}

extension XeerpeEffect {
    /// A tunnel of dotted rounded rectangles drawn over the view, seen from
    /// its mouth, with a band of light running inward: each pass in the
    /// next of `colors`, repainting the rings it has crossed. The far end
    /// leans toward `focus` (-1...1; `.tilt` follows the device or the
    /// pointer). `rings` deep; at `speed` 1 a pass takes 2 s. The band holds
    /// still under Reduce Motion. Takes no touches.
    public static func dotTunnel(colors: [Color] = [Color(red: 1, green: 0.35, blue: 0.55), Color(red: 0.55, green: 0.45, blue: 1), Color(red: 0.4, green: 0.75, blue: 1)],
                                 rings: Int = 32, focus: XeerpeVector = .constant(.zero), speed: Double = 1) -> XeerpeEffect {
        let palette = colors.isEmpty ? [Color.white] : colors
        let v = speed.isFinite ? max(speed, 0) : 1
        let n = min(max(rings, 1), 200)
        return XeerpeEffect(name: "dotTunnel", slot: .overlay, claims: [.dotTunnel], inputs: v == 0 ? focus.inputs : focus.inputs.union(.time)) { view, ctx in
            // Still: the band rests a little way in.
            let still = ctx.reduceMotion || v == 0
            let t = still ? 0.8 : ctx.time, speedNow = still ? 1 : v
            let f = focus.value(in: ctx)
            let band = Xeerpe.tunnelBand(rings: n, time: t, speed: speedNow)
            let pass = Xeerpe.tunnelPass(time: t, speed: speedNow)
            let now = pass % palette.count, before = (pass + palette.count - 1) % palette.count
            return AnyView(view.overlay {
                Canvas { c, size in
                    let dots = Xeerpe.tunnelDots(rings: n, size: size, band: band, focus: f)
                    guard !dots.isEmpty else { return }
                    var base = XeerpeParticleBatch(), lit = XeerpeParticleBatch()
                    for d in dots {
                        let depth = 1 - 0.55 * Double(d.ring) / Double(max(n - 1, 1))
                        let color = Double(d.ring) < band ? now : before
                        base.add(dot: d.position, radius: d.radius * (1 + 0.6 * d.glow), color: color, alpha: (0.22 + 0.78 * d.glow) * depth)
                        if d.glow > 0.3 { lit.add(dot: d.position, radius: d.radius * 1.6, color: color, alpha: d.glow) }
                    }
                    base.draw(in: &c, palette: palette)
                    c.blendMode = .plusLighter
                    c.drawLayer { g in
                        g.addFilter(.blur(radius: 6))
                        lit.draw(in: &g, palette: palette)
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            })
        }
    }
}
