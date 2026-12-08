import SwiftUI
import Testing
@testable import xeerpe

@Suite struct CurveTests {
    let all: [XeerpeCurve] = [.linear, .easeIn, .easeOut, .easeInOut, .back, .bounce, .elastic, .steps(4)]

    @Test func everyCurveStartsAtZeroAndEndsAtOne() {
        for c in all {
            #expect(abs(c(0)) < 1e-9)
            #expect(abs(c(1) - 1) < 1e-9)
            #expect(c(-2) == c(0) && c(3) == c(1))
            #expect(c(.nan) == c(0))
        }
    }

    @Test func plainCurvesNeverTurnBack() {
        for c in [XeerpeCurve.linear, .easeIn, .easeOut, .easeInOut, .steps(5)] {
            var last = -1.0
            for t in stride(from: 0.0, through: 1, by: 0.01) { #expect(c(t) >= last - 1e-12); last = c(t) }
        }
    }

    @Test func easingsBendTheRightWay() {
        #expect(XeerpeCurve.easeIn(0.5) < 0.5)
        #expect(XeerpeCurve.easeOut(0.5) > 0.5)
        #expect(abs(XeerpeCurve.easeInOut(0.5) - 0.5) < 1e-9)
        #expect(XeerpeCurve.steps(4)(0.3) == 0.25)
        #expect(XeerpeCurve.steps(0)(0.7) == 0 && XeerpeCurve.steps(0)(1) == 1)
    }

    @Test func easingsMirrorEachOther() {
        for t in stride(from: 0.0, through: 1, by: 0.05) {
            #expect(abs(XeerpeCurve.easeIn(t) - (1 - XeerpeCurve.easeOut(1 - t))) < 1e-9)
            #expect(abs(XeerpeCurve.easeInOut(t) + XeerpeCurve.easeInOut(1 - t) - 1) < 1e-9)
        }
    }

    /// Only steps jump; every other curve moves without breaks.
    @Test func smoothCurvesHaveNoJumps() {
        for c in [XeerpeCurve.linear, .easeIn, .easeOut, .easeInOut, .back, .bounce, .elastic] {
            for t in stride(from: 0.0, to: 1, by: 0.001) { #expect(abs(c(t + 0.001) - c(t)) < 0.03) }
        }
    }

    @Test func backAndElasticOvershootWhileBounceStaysInside() {
        let ts = Array(stride(from: 0.0, through: 1, by: 0.005))
        #expect(ts.contains { XeerpeCurve.back($0) > 1.05 })
        #expect(ts.contains { XeerpeCurve.elastic($0) > 1.05 })
        #expect(ts.allSatisfy { (0...1.0000001).contains(XeerpeCurve.bounce($0)) })
        // A bounce falls back after its first landing.
        #expect(ts.contains { XeerpeCurve.bounce($0) < XeerpeCurve.bounce(max($0 - 0.05, 0)) })
    }
}

@MainActor
@Suite struct SignalShapingTests {
    func at(_ v: XeerpeValue, _ time: Double = 0) -> Double { v.value(in: XeerpeContext(time: time)) }

    @Test func easedMapsThroughTheCurve() {
        let p = XeerpeValue.constant(0.5)
        #expect(at(p.eased(.easeIn)) == XeerpeCurve.easeIn(0.5))
        #expect(XeerpeValue.hover(from: 0, to: 1).eased(.back).inputs == .hover)
    }

    @Test func staggerStartsItemsOneAfterAnother() {
        let n = 5
        func local(_ i: Int, _ p: Double, spread: Double = 0.6) -> Double { at(XeerpeValue.constant(p).stagger(i, of: n, spread: spread)) }
        #expect(local(0, 0) == 0 && local(n - 1, 1) == 1)
        for p in stride(from: 0.0, through: 1, by: 0.1) {
            for i in 1..<n { #expect(local(i - 1, p) >= local(i, p)) }
        }
        #expect(local(0, 0.5) > 0 && local(n - 1, 0.5) < 1)
        for p in [0.0, 0.3, 1] { #expect(local(3, p, spread: 0) == p) }
        #expect(at(XeerpeValue.constant(0.4).stagger(0, of: 1)) == 0.4)
    }

    /// At full spread each item has its own quarter of the way, one after another.
    @Test func fullSpreadMovesItemsStrictlyInTurn() {
        func local(_ i: Int, _ p: Double) -> Double { at(XeerpeValue.constant(p).stagger(i, of: 4, spread: 1)) }
        #expect(abs(local(0, 0.125) - 0.5) < 1e-9 && local(1, 0.125) == 0)
        #expect(local(0, 0.25) == 1 && local(1, 0.25) == 0)
        #expect(abs(local(1, 0.375) - 0.5) < 1e-9 && local(2, 0.375) == 0)
        #expect(local(3, 0.99) < 1 && local(3, 1) == 1)
    }

    @Test func noiseIsSmoothBoundedAndSeeded() {
        let v = XeerpeValue.noise(period: 1, from: -2, to: 3)
        #expect(v.inputs == .time)
        var last = at(v, 0)
        for t in stride(from: 0.0, to: 6, by: 0.01) {
            let x = at(v, t)
            #expect((-2...3).contains(x))
            #expect(abs(x - last) < 0.2)
            last = x
        }
        #expect(at(v, 2.37) == at(v, 2.37))
        // It eases through each of its turning points instead of changing direction sharply.
        for k in 1...4 { #expect(abs(at(v, Double(k) + 0.01) - at(v, Double(k))) < 0.01) }
        let a = (0..<20).map { at(.noise(seed: 1), Double($0) * 0.7) }, b = (0..<20).map { at(.noise(seed: 2), Double($0) * 0.7) }
        #expect(a != b)
        #expect(Set(a.map { ($0 * 100).rounded() }).count > 5)
    }

    @Test func noiseSurvivesAnyClock() {
        for t in [1e30, -1e30, -3.5, .infinity, .nan] { #expect((0...1).contains(at(.noise(), t))) }
    }

    @Test func noiseHoldsStillUnderReduceMotion() {
        let v = XeerpeValue.noise(period: 1)
        #expect(v.value(in: XeerpeContext(time: 0.3, reduceMotion: true)) == v.value(in: XeerpeContext(time: 4.1, reduceMotion: true)))
    }

    @Test func animatingBuildsAChainFromTheValue() {
        _ = Color.red.xeerpe(animating: 0.5) { p in .opacity(p) }
        _ = Color.red.xeerpe(animating: AnimatablePair(0.2, 0.4)) { v in .blur(v.first * 10).scale(1 + v.second) }
    }
}
