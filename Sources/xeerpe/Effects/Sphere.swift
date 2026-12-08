import SwiftUI

extension Xeerpe {
    /// `n` points spread evenly over the unit sphere on a Fibonacci spiral,
    /// from y -1 to 1.
    static func spherePoints(_ n: Int) -> [SIMD3<Double>] {
        guard n > 0 else { return [] }
        let golden = Double.pi * (3 - 5.0.squareRoot())
        return (0..<n).map { i in
            let y = (Double(i) + 0.5) / Double(n) * 2 - 1
            let r = (1 - y * y).squareRoot(), a = Double(i) * golden
            return SIMD3(cos(a) * r, y, sin(a) * r)
        }
    }

    /// One dot of a dotted sphere as drawn: `position` -1...1 from the
    /// center (y down), `depth` -1 (back) to 1 (facing the viewer), and
    /// `light` 0...1.
    struct SphereDot {
        var position: CGPoint
        var depth: Double
        var light: Double
    }

    /// Where point `p` of a unit sphere lands once the sphere has turned
    /// `turn` radians about its vertical axis. `shade` 0...1 moves the light
    /// from the viewer round to behind the sphere, like the phases of the
    /// moon (0 full, 0.5 half, 1 new). `ripple` 0...1 sends waves across the
    /// surface; `drape` 0...1 lifts the lower edge into a wavy hem, like
    /// cloth. `time` moves the waves and the hem.
    static func sphereDot(_ p: SIMD3<Double>, turn: Double, time: Double, shade: Double, ripple: Double, drape: Double) -> SphereDot {
        let c = cos(turn), s = sin(turn)
        var x = p.x * c + p.z * s, y = p.y, z = -p.x * s + p.z * c
        let around = atan2(z, x)
        let lit = clampUnit(shade) * .pi
        let facing = x * sin(lit) + z * cos(lit)
        let light = smooth(-0.1, 0.25, facing)
        let k = clampUnit(ripple)
        if k > 0 {
            let r = 1 + 0.08 * k * sin(10 * y + 4 * around - 3 * time)
            x *= r; y *= r; z *= r
        }
        let d = clampUnit(drape)
        if d > 0 {
            let hem = 1 - d * (0.35 + 0.08 * sin(6 * around + 2 * time))
            if y > hem { y = hem - (y - hem) * 0.3 }
        }
        return SphereDot(position: CGPoint(x: x, y: y), depth: z, light: light)
    }

    private static func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = min(max((x - a) / (b - a), 0), 1)
        return t * t * (3 - 2 * t)
    }
}

extension XeerpeEffect {
    /// A sphere of `count` dots in `color`, turning slowly, drawn over the
    /// view and fitted to its smaller side: a status orb for idle,
    /// searching and done. Dots facing away are dimmer and smaller. `shade`
    /// 0...1 turns the light from full to new moon, `ripple` 0...1 sends
    /// waves over it, `drape` 0...1 lifts its lower edge into a hem. Each is
    /// a signal, so a job's phase or a hover can move it. At `speed` 1 it
    /// turns once every 10 s. Still under Reduce Motion.
    public static func dotSphere(_ color: Color = .white, count: Int = 900, shade: XeerpeValue = 0, ripple: XeerpeValue = 0,
                                 drape: XeerpeValue = 0, speed: Double = 1) -> XeerpeEffect {
        let points = Xeerpe.spherePoints(min(max(count, 0), 5000))
        let v = speed.isFinite ? speed : 0
        let inputs = shade.inputs.union(ripple.inputs).union(drape.inputs).union(.time)
        return XeerpeEffect(name: "dotSphere", slot: .overlay, claims: [.dotSphere], inputs: inputs) { view, ctx in
            let t = ctx.reduceMotion ? 0 : ctx.time
            let sh = shade.value(in: ctx), rp = ripple.value(in: ctx), dr = drape.value(in: ctx)
            return AnyView(view.overlay {
                Canvas { c, size in
                    let radius = min(size.width, size.height) / 2 * 0.92
                    guard radius > 0 else { return }
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let dot = max(radius * 0.016, 0.6)
                    var batch = XeerpeParticleBatch()
                    for p in points {
                        let q = Xeerpe.sphereDot(p, turn: t * v * 2 * .pi / 10, time: t, shade: sh, ripple: rp, drape: dr)
                        let front = (q.depth + 1) / 2
                        let alpha = (0.22 + 0.78 * q.light) * (q.depth > 0 ? 1 : 0.35)
                        batch.add(dot: CGPoint(x: center.x + q.position.x * radius, y: center.y + q.position.y * radius),
                                  radius: dot * (0.55 + 0.45 * front), color: 0, alpha: alpha)
                    }
                    batch.draw(in: &c, palette: [color])
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            })
        }
    }
}

extension XeerpeEffect {
    /// Swells the content's own shape into a glossy cushion, highest in its
    /// middle and rounding off `depth` points in from its outline: a blob,
    /// a symbol or a word turns into a soft 3D toy. Lit from the top-left,
    /// moved by `light`, with a specular spot (`gloss` 0...1) and a rainbow
    /// rim where the surface turns away (`iridescence` 0...1). 0 depth
    /// leaves the content alone. Cost grows with the area; not drawn on
    /// watchOS.
    public static func inflate(depth: Double = 14, light: XeerpeVector = .tilt, gloss: Double = 0.8, iridescence: Double = 0.6) -> XeerpeEffect {
        #if os(watchOS)
        .passthrough("inflate", claims: [.inflate], inputs: light.inputs)
        #else
        let d = depth.isFinite ? max(depth, 0) : 0
        let g = Float(Xeerpe.clampUnit(gloss)), i = Float(Xeerpe.clampUnit(iridescence))
        return .shader("inflate", claims: [.inflate], inputs: light.inputs) { ctx in
            .layer(XeerpeShaders.library.xeerpeInflate(.boundingRect, .float(Float(d)), .float2(light.value(in: ctx)), .float(g), .float(i)),
                   maxSampleOffset: .zero, enabled: d > 0)
        }
        #endif
    }
}
