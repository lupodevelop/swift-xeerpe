import SwiftUI

extension Xeerpe {
    /// Heights 0...1 of `count` columns of a voice waveform at `level`
    /// 0...1: two travelling waves under an envelope that is highest in the
    /// middle and zero at the ends, over a faint floor so silence still
    /// shows a line.
    static func voiceHeights(count: Int, level: Double, time: Double) -> [Double] {
        guard count > 0 else { return [] }
        let l = clampUnit(level), t = time.isFinite ? time : 0
        return (0..<count).map { i in
            let x = count == 1 ? 0.5 : Double(i) / Double(count - 1)
            let envelope = pow(sin(.pi * x), 1.5)
            let w = 0.6 + 0.25 * sin(x * 11 + t * 4.3) + 0.15 * sin(x * 23 - t * 6.1)
            return min(max(0.04 + 0.96 * l * envelope * w, 0), 1)
        }
    }
}

extension XeerpeEffect {
    /// A voice waveform of glowing dots along the bottom edge of the view,
    /// colored across `colors`, swelling with `level` 0...1 (a microphone,
    /// a model speaking, any signal). `columns` across, up to `height`
    /// points tall. Takes no touches; still under Reduce Motion.
    public static func voiceWave(level: XeerpeValue, colors: [Color] = [Color(red: 0.3, green: 0.55, blue: 1), Color(red: 0.62, green: 0.4, blue: 1),
                                                                       Color(red: 1, green: 0.4, blue: 0.7), Color(red: 1, green: 0.65, blue: 0.35)],
                                 columns: Int = 48, height: Double = 64) -> XeerpeEffect {
        let palette = colors.isEmpty ? [Color.white] : colors
        let n = min(max(columns, 1), 400), tall = height.isFinite ? max(height, 4) : 64
        return XeerpeEffect(name: "voiceWave", slot: .overlay, claims: [.voiceWave], inputs: level.inputs.union(.time)) { view, ctx in
            let hs = Xeerpe.voiceHeights(count: n, level: level.value(in: ctx), time: ctx.reduceMotion ? 0 : ctx.time)
            return AnyView(view.overlay {
                Canvas { c, size in
                    let step = size.width / Double(n), r = max(step * 0.22, 0.75)
                    let mid = size.height - tall / 2
                    var batch = XeerpeParticleBatch()
                    for (i, h) in hs.enumerated() {
                        let x = (Double(i) + 0.5) * step
                        let color = i * palette.count / n
                        let k = max(Int(h * tall / 2 / (r * 3)), 0)
                        for j in -k...k {
                            let fade = k == 0 ? 1 : 1 - 0.6 * Double(abs(j)) / Double(k)
                            batch.add(dot: CGPoint(x: x, y: mid + Double(j) * r * 3), radius: r, color: color, alpha: fade)
                        }
                    }
                    c.blendMode = .plusLighter
                    c.drawLayer { g in
                        g.addFilter(.blur(radius: r * 3))
                        batch.draw(in: &g, palette: palette)
                    }
                    batch.draw(in: &c, palette: palette)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            })
        }
    }
}
