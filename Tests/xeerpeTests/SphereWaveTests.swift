import SwiftUI
import Testing
@testable import xeerpe

@Suite struct DotSphereTests {
    @Test func pointsCoverTheUnitSphereEvenly() {
        let pts = Xeerpe.spherePoints(400)
        #expect(pts.count == 400)
        for p in pts { #expect(abs((p.x * p.x + p.y * p.y + p.z * p.z).squareRoot() - 1) < 1e-9) }
        // As many above the equator as below.
        let up = pts.filter { $0.y < 0 }.count
        #expect(abs(up - 200) <= 2)
        #expect(Xeerpe.spherePoints(0).isEmpty && Xeerpe.spherePoints(-3).isEmpty)
    }

    private func dots(shade: Double = 0, ripple: Double = 0, drape: Double = 0) -> [Xeerpe.SphereDot] {
        Xeerpe.spherePoints(600).map { Xeerpe.sphereDot($0, turn: 0, time: 0, shade: shade, ripple: ripple, drape: drape) }
    }

    @Test func facingDotsAreLitWhenShadeIsZero() {
        let front = dots().filter { $0.depth > 0.5 }
        #expect(!front.isEmpty)
        #expect(front.allSatisfy { $0.light > 0.9 })
    }

    /// Shade moves the light round: at 0.5 it comes from the side, so one
    /// half of the face is lit and the other dark, like a half moon.
    @Test func shadeTurnsTheLightLikeAMoonPhase() {
        let face = dots(shade: 0.5).filter { $0.depth > 0.3 }
        let left = face.filter { $0.position.x < -0.3 }.map(\.light), right = face.filter { $0.position.x > 0.3 }.map(\.light)
        let l = left.reduce(0, +) / Double(left.count), r = right.reduce(0, +) / Double(right.count)
        #expect(abs(l - r) > 0.5)
        let dark = dots(shade: 1).filter { $0.depth > 0.5 }
        #expect(dark.allSatisfy { $0.light < 0.1 })
    }

    @Test func drapeLiftsTheLowerEdge() {
        let still = dots().map(\.position.y).max() ?? 0, draped = dots(drape: 1).map(\.position.y).max() ?? 0
        #expect(still > 0.99)
        #expect(draped < 0.75)
        #expect(dots(drape: 1).map(\.position.y).min()! < -0.99)
    }

    /// Below the hem the cloth folds back up instead of stopping flat on it.
    @Test func drapeFoldsTheBottomBackUp() {
        let pole = Xeerpe.sphereDot(SIMD3(0, 1, 0), turn: 0, time: 0, shade: 0, ripple: 0, drape: 1)
        #expect(pole.position.y < 0.6)
    }

    /// A quarter turn carries the point on the right round to the back.
    @Test func turningCarriesTheRightSideBehind() {
        let q = Xeerpe.sphereDot(SIMD3(1, 0, 0), turn: .pi / 2, time: 0, shade: 0, ripple: 0, drape: 0)
        #expect(abs(q.position.x) < 1e-9)
        #expect(q.depth < -0.99)
    }

    @Test func rippleMovesDotsOffTheSphere() {
        let r = dots(ripple: 1).map { hypot($0.position.x, $0.position.y) }
        #expect(r.contains { $0 > 1.02 })
        #expect(dots().allSatisfy { hypot($0.position.x, $0.position.y) <= 1.000001 })
    }

    @MainActor
    @Test func declaresTimeAndItsProperty() {
        let e = XeerpeEffect.dotSphere()
        #expect(e.inputs.contains(.time))
        #expect(e.claims == [.dotSphere])
        #expect(XeerpeEffect.dotSphere(shade: .hover(from: 0, to: 1)).inputs.contains(.hover))
    }
}

#if os(macOS)
@MainActor
private var halves: some View {
    Canvas { c, s in
        c.fill(Path(CGRect(x: 0, y: 0, width: s.width / 2, height: s.height)), with: .color(.black))
        c.fill(Path(CGRect(x: s.width / 2, y: 0, width: s.width / 2, height: s.height)), with: .color(.white))
    }.frame(width: 100, height: 40)
}

@MainActor
private var grey: some View {
    Canvas { c, s in c.fill(Path(CGRect(origin: .zero, size: s)), with: .color(Color(red: 0.3, green: 0.55, blue: 0.8))) }
        .frame(width: 40, height: 40)
}

@MainActor
@Suite struct FringeWaveTests {
    @Test func atRestTheContentIsLeftAlone() throws {
        let plain = try #require(render(halves, nil))
        for p in [0.0, 1, -1, .nan] {
            #expect(try #require(render(halves, .fringeWave(progress: .constant(p)))).bytes == plain.bytes)
        }
    }

    /// Mid-way the band sits on the middle: the edge there splits into
    /// colors, while the far ends of the view are untouched.
    @Test func theBandSplitsColorsWhereItIs() throws {
        let plain = try #require(render(halves, nil))
        let p = try #require(render(halves, .fringeWave(progress: 0.5, width: 0.2, tint: .clear)))
        #expect((44..<56).map { pixel(p, $0, 20) }.contains { abs(Int($0[0]) - Int($0[2])) > 40 })
        #expect(pixel(p, 2, 20) == pixel(plain, 2, 20))
        #expect(pixel(p, 97, 20) == pixel(plain, 97, 20))
    }
}

@MainActor
@Suite struct ColorDitherTests {
    @Test func twoLevelsLeaveOnlyFullOrEmptyChannels() throws {
        let p = try #require(render(grey, .colorDither(levels: 2)))
        var seen = Set<UInt8>()
        for x in 0..<40 { for y in 0..<40 { for c in 0..<3 { seen.insert(pixel(p, x, y)[c]) } } }
        #expect(seen == [0, 255])
    }

    @Test func manyLevelsStayCloseToTheContent() throws {
        let plain = try #require(render(grey, nil)), p = try #require(render(grey, .colorDither(levels: 64)))
        for (x, y) in [(3, 3), (20, 20), (37, 11)] {
            for c in 0..<3 { #expect(abs(Int(pixel(p, x, y)[c]) - Int(pixel(plain, x, y)[c])) < 12) }
        }
    }

    @Test func pixelSizeMakesCellsWhole() throws {
        let p = try #require(render(grey, .colorDither(levels: 2, pixel: 4)))
        for cx in 0..<10 {
            #expect(pixel(p, cx * 4, 8) == pixel(p, cx * 4 + 3, 11))
        }
    }
}
#endif

#if os(macOS)
@MainActor
@Suite struct InflateTests {
    /// A mid-grey disc 60 points wide in a clear 80-point square.
    private var disc: some View {
        Canvas { c, s in c.fill(Path(ellipseIn: CGRect(x: 10, y: 10, width: 60, height: 60)), with: .color(white: 0.5)) }
            .frame(width: 80, height: 80)
    }

    @Test func zeroDepthLeavesTheContentAlone() throws {
        let plain = try #require(render(disc, nil))
        for d in [0.0, -3, .nan] {
            #expect(try #require(render(disc, .inflate(depth: d, light: XeerpeVector.constant(.zero)))).bytes == plain.bytes)
        }
    }

    @Test func nothingSpillsOutsideTheShape() throws {
        let p = try #require(render(disc, .inflate(depth: 12, light: XeerpeVector.constant(.zero))))
        for (x, y) in [(2, 2), (77, 40), (40, 77), (12, 12)] { #expect(pixel(p, x, y)[3] == 0) }
    }

    /// The light comes from the top-left, so the slope facing it is brighter
    /// than the one facing away.
    @Test func theSideFacingTheLightIsBrighter() throws {
        let p = try #require(render(disc, .inflate(depth: 12, light: XeerpeVector.constant(.zero), gloss: 0, iridescence: 0)))
        // 3 points in from the outline, on the diagonal.
        #expect(Int(pixel(p, 21, 21)[0]) > Int(pixel(p, 59, 59)[0]) + 30)
    }

    @Test func readsOnlyItsLightSignal() {
        #expect(XeerpeEffect.inflate(light: .tilt).inputs == .tilt)
        #expect(XeerpeEffect.inflate().claims == [.inflate])
    }
}
#endif
