import SwiftUI
import Testing
@testable import xeerpe

@Suite struct TunnelTests {
    let size = CGSize(width: 200, height: 300)

    func dots(time: Double = 0, focus: CGPoint = .zero, rings: Int = 12) -> [Xeerpe.TunnelDot] {
        Xeerpe.tunnelDots(rings: rings, size: size, band: Xeerpe.tunnelBand(rings: rings, time: time, speed: 1), focus: focus)
    }

    func ring(_ all: [Xeerpe.TunnelDot], _ k: Int) -> [Xeerpe.TunnelDot] { all.filter { $0.ring == k } }

    func box(_ ds: [Xeerpe.TunnelDot]) -> CGRect {
        let xs = ds.map(\.position.x), ys = ds.map(\.position.y)
        return CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
    }

    func centroid(_ ds: [Xeerpe.TunnelDot]) -> CGPoint {
        CGPoint(x: ds.map(\.position.x).reduce(0, +) / Double(ds.count), y: ds.map(\.position.y).reduce(0, +) / Double(ds.count))
    }

    @Test func ringsNestInsideOneAnotherAndShrink() {
        let all = dots()
        #expect(Set(all.map(\.ring)) == Set(0..<12))
        #expect(CGRect(origin: .zero, size: size).insetBy(dx: -0.5, dy: -0.5).contains(box(ring(all, 0))))
        for k in 1..<12 {
            let outer = box(ring(all, k - 1)), inner = box(ring(all, k))
            #expect(outer.contains(inner))
            #expect(inner.width < outer.width)
            #expect(ring(all, k).count <= ring(all, k - 1).count)
            #expect(ring(all, k)[0].radius < ring(all, k - 1)[0].radius)
        }
    }

    @Test func focusPullsTheFarEndAndLeavesTheMouth() {
        let still = dots(), moved = dots(focus: CGPoint(x: 1, y: -1))
        let mouth = centroid(ring(moved, 0)), deep = centroid(ring(moved, 11)), middle = centroid(ring(still, 11))
        #expect(abs(mouth.x - centroid(ring(still, 0)).x) < 1)
        #expect(deep.x > middle.x + 10 && deep.y < middle.y - 10)
    }

    /// One bright band: it sits on one ring and travels from the mouth inward.
    @Test func theGlowTravelsInward() {
        func brightest(_ t: Double) -> Int {
            let all = dots(time: t)
            return (0..<12).max { ring(all, $0)[0].glow < ring(all, $1)[0].glow }!
        }
        let path = stride(from: 0.05, to: 1.9, by: 0.3).map(brightest)
        #expect(path == path.sorted())
        #expect(path.first! < path.last!)
        let all = dots(time: 0.7)
        #expect(all.allSatisfy { (0...1).contains($0.glow) })
        #expect(all.contains { $0.glow > 0.9 } && all.contains { $0.glow < 0.1 })
    }

    /// Walking the outline goes all the way round without jumps and never leaves the rectangle.
    @Test func theOutlineIsOneUnbrokenLoop() {
        let rect = CGRect(x: 10, y: 20, width: 120, height: 60)
        let pts = stride(from: 0.0, through: 1, by: 0.002).map { Xeerpe.roundedRectPoint(rect, corner: 15, at: $0) }
        #expect(pts.allSatisfy { rect.insetBy(dx: -1e-6, dy: -1e-6).contains($0) })
        for (a, b) in zip(pts, pts.dropFirst()) { #expect(hypot(a.x - b.x, a.y - b.y) < 1.5) }
        #expect(hypot(pts[0].x - pts.last!.x, pts[0].y - pts.last!.y) < 1e-6)
        // The rounded corners keep the outline clear of the rectangle's own corners.
        #expect(pts.allSatisfy { hypot($0.x - rect.maxX, $0.y - rect.minY) > 4 })
    }

    @Test func eachPassTakesTheNextColor() {
        #expect(Xeerpe.tunnelPass(time: 0.5, speed: 1) == 0)
        #expect(Xeerpe.tunnelPass(time: 2.5, speed: 1) == 1)
        #expect(Xeerpe.tunnelPass(time: 2.5, speed: 2) == 2)
    }

    @Test func badInputIsSafe() {
        #expect(Xeerpe.tunnelDots(rings: 0, size: size, band: 0, focus: .zero).isEmpty)
        #expect(Xeerpe.tunnelDots(rings: 5, size: .zero, band: 0, focus: .zero).isEmpty)
        #expect(Xeerpe.tunnelBand(rings: 5, time: .nan, speed: .infinity) == -1)
        let odd = Xeerpe.tunnelDots(rings: 5, size: size, band: .nan, focus: CGPoint(x: Double.nan, y: 9))
        #expect(!odd.isEmpty)
        #expect(odd.allSatisfy { $0.position.x.isFinite && $0.position.y.isFinite && (0...1).contains($0.glow) })
        #expect(Xeerpe.tunnelPass(time: .nan, speed: 1) == 0)
        #expect(Xeerpe.tunnelPass(time: 1e300, speed: 1e300) >= 0)
    }

    @MainActor
    @Test func readsTimeAndItsFocus() {
        let e = XeerpeEffect.dotTunnel(focus: .tilt)
        #expect(e.inputs.isSuperset(of: [.time, .tilt]))
        #expect(XeerpeEffect.dotTunnel(focus: .tilt, speed: 0).inputs == .tilt)
        #expect(e.claims == [.dotTunnel])
    }
}
