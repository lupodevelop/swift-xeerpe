import SwiftUI

/// The shape of a change from 0 to 1. Every curve starts at 0 and ends at
/// 1; input outside 0...1 is clamped and NaN counts as 0.
public enum XeerpeCurve: Sendable, Hashable {
    case linear
    /// Slow start.
    case easeIn
    /// Slow finish.
    case easeOut
    /// Slow start and finish.
    case easeInOut
    /// Overshoots the end a little and settles back.
    case back
    /// Lands at the end, bounces three times lower each time.
    case bounce
    /// Springs past the end and wobbles into place.
    case elastic
    /// Jumps in `n` equal steps (1 or more).
    case steps(Int)

    /// The curve at `t`.
    public func callAsFunction(_ t: Double) -> Double {
        let x = t.isNaN ? 0 : min(max(t, 0), 1)
        switch self {
        case .linear: return x
        case .easeIn: return x * x * x
        case .easeOut: let u = 1 - x; return 1 - u * u * u
        case .easeInOut: return x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2
        case .back:
            let c = 1.70158, u = x - 1
            return 1 + (c + 1) * u * u * u + c * u * u
        case .bounce:
            let n = 7.5625, d = 2.75
            if x < 1 / d { return n * x * x }
            if x < 2 / d { let u = x - 1.5 / d; return n * u * u + 0.75 }
            if x < 2.5 / d { let u = x - 2.25 / d; return n * u * u + 0.9375 }
            let u = x - 2.625 / d
            return min(n * u * u + 0.984375, 1)
        case .elastic:
            if x == 0 || x == 1 { return x }
            return pow(2, -10 * x) * sin((x * 10 - 0.75) * 2 * .pi / 3) + 1
        case .steps(let n):
            let k = Double(max(n, 1))
            return x >= 1 ? 1 : (x * k).rounded(.down) / k
        }
    }
}

extension XeerpeSignal where Value == Double {
    /// This signal, read as 0...1, passed through `curve`: a hover that
    /// overshoots with `.back`, a progress that lands with `.bounce`.
    public func eased(_ curve: XeerpeCurve) -> XeerpeValue { map { curve($0) } }

    /// The share of this progress (0...1) that belongs to item `index` of
    /// `count`, for lists that animate one item after another from one
    /// value. `spread` 0...1 is how far apart they start: 0 moves every item
    /// together over the whole way, 1 gives each item its own 1/count of
    /// the way, one after another.
    public func stagger(_ index: Int, of count: Int, spread: Double = 0.5) -> XeerpeValue {
        let n = Swift.max(count, 1), i = Swift.min(Swift.max(index, 0), n - 1)
        let s = spread.isFinite ? Swift.min(Swift.max(spread, 0), 1) : 0.5
        // Item i runs while x * total goes from s * i to s * i + 1.
        let total = 1 + s * Double(n - 1), offset = s * Double(i)
        return map { p in
            let x = p.isNaN ? 0 : p
            return x >= 1 ? 1 : Swift.min(Swift.max(x * total - offset, 0), 1)
        }
    }
}

extension XeerpeValueConvertible where Self == XeerpeValue {
    /// A value that wanders smoothly between `from` and `to`, turning about
    /// once every `period` seconds, like a flame or a hand that is never
    /// quite still. The same `seed` always gives the same path. Holds still
    /// under Reduce Motion.
    public static func noise(period: Double = 2, from: Double = 0, to: Double = 1, seed: Int = 0) -> XeerpeValue {
        let p = period.isFinite && period > 0 ? period : 2
        return XeerpeSignal(inputs: .time) { ctx in
            // Wrapped so the cell index always fits in an Int.
            let u = ctx.reduceMotion || !ctx.time.isFinite ? 0 : (ctx.time / p).truncatingRemainder(dividingBy: 1_000_000)
            let i = u.rounded(.down), f = u - i
            let a = Xeerpe.unit(Int(i), seed &+ 31), b = Xeerpe.unit(Int(i) + 1, seed &+ 31)
            let s = f * f * (3 - 2 * f)
            return from + (to - from) * (a + (b - a) * s)
        }
    }
}

/// Drives a chain from a value SwiftUI can animate, so `withAnimation`
/// moves any effect parameter frame by frame.
struct XeerpeAnimating<V: VectorArithmetic>: ViewModifier, Animatable {
    nonisolated(unsafe) var value: V
    let build: @MainActor (V) -> XeerpeChain

    nonisolated var animatableData: V {
        get { value }
        set { value = newValue }
    }

    func body(content: Content) -> some View {
        content.modifier(XeerpeModifier(chain: build(value)))
    }
}

extension View {
    /// Applies the chain `build` makes from `value`. Change `value` inside
    /// `withAnimation` and the chain is rebuilt at every in-between value,
    /// so any parameter of any effect follows the animation, its curve and
    /// its springs. Pairs of values animate together as an `AnimatablePair`.
    ///
    ///     card.xeerpe(animating: sent ? 1.0 : 0) { p in
    ///         .fringeWave(progress: p).scale(1 + 0.04 * sin(p * .pi))
    ///     }
    public func xeerpe<V: VectorArithmetic>(animating value: V, @XeerpeBuilder _ build: @escaping @MainActor (V) -> XeerpeChain) -> some View {
        modifier(XeerpeAnimating(value: value, build: build))
    }
}
