import SwiftUI
import Testing
@testable import xeerpe

@Suite struct PolylineTests {
    @Test func rectangleLengthAndPoints() {
        let line = XeerpePolyline(Path(CGRect(x: 0, y: 0, width: 100, height: 50)))
        #expect(abs(line.length - 300) < 0.01)
        let a = line.point(at: 100.0 / 300), b = line.point(at: 0.5)
        #expect(hypot(a.x - 100, a.y) < 0.01)
        #expect(hypot(b.x - 100, b.y - 50) < 0.01)
    }

    @Test func curvesAreFlattenedCloseToTheirLength() {
        let r = 40.0
        let line = XeerpePolyline(Path(ellipseIn: CGRect(x: 0, y: 0, width: r * 2, height: r * 2)))
        let circumference = 2 * Double.pi * r
        #expect(abs(line.length - circumference) / circumference < 0.01)
        // 16 segments per curve keep every point within 0.1 of the circle.
        let worst = stride(from: 0.0, to: 1, by: 0.002).map { f in
            let p = line.point(at: f)
            return abs(hypot(p.x - r, p.y - r) - r)
        }.max() ?? 0
        #expect(worst < 0.1)
    }

    @Test func shortSegmentsCount() {
        var path = Path()
        path.move(to: .zero)
        for i in 1...10 { path.addLine(to: CGPoint(x: Double(i) * 0.5, y: 0)) }
        #expect(abs(XeerpePolyline(path).length - 5) < 0.001)
    }

    @Test func fractionWrapsAndBadInputIsSafe() {
        let line = XeerpePolyline(Path(CGRect(x: 0, y: 0, width: 100, height: 50)))
        let a = line.point(at: 0.25), b = line.point(at: 1.25), c = line.point(at: -0.75)
        #expect(hypot(a.x - b.x, a.y - b.y) < 0.01)
        #expect(hypot(a.x - c.x, a.y - c.y) < 0.01)
        _ = line.point(at: .nan)
        #expect(XeerpePolyline(Path()).point(at: 0.3) == .zero)
    }

    @Test func separateSubpathsAreNotJoined() {
        var path = Path()
        path.move(to: .zero); path.addLine(to: CGPoint(x: 10, y: 0))
        path.move(to: CGPoint(x: 0, y: 100)); path.addLine(to: CGPoint(x: 10, y: 100))
        #expect(abs(XeerpePolyline(path).length - 20) < 0.01)
    }
}

#if os(macOS)
@MainActor
@Suite struct TrailEffectTests {
    @Test func declaresTimeAndItsProperty() {
        let e = XeerpeEffect.trail(along: Rectangle())
        #expect(e.inputs.contains(.time))
        #expect(e.claims == [.trail])
    }

    /// Particles sit on the outline, so the middle of an inset square stays empty.
    @Test func particlesStayOnThePath() throws {
        let e = XeerpeEffect.trail(along: Rectangle().inset(by: 10), colors: [.white], count: 120, size: 2)
        let p = try #require(render(Color.clear.frame(width: 100, height: 100), e, XeerpeContext(time: 1, size: CGSize(width: 100, height: 100))))
        #expect(pixel(p, 50, 50)[3] == 0)
        var lit = 0
        for x in 10..<90 { lit += Int(pixel(p, x, 10)[3]) + Int(pixel(p, x, 9)[3]) + Int(pixel(p, x, 11)[3]) }
        #expect(lit > 0)
    }
}
#endif
