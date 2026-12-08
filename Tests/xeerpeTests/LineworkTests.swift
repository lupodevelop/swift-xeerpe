import SwiftUI
import Testing
@testable import xeerpe

#if os(macOS)
private func lum(_ c: [UInt8]) -> Int { (Int(c[0]) * 3 + Int(c[1]) * 6 + Int(c[2])) / 10 }

/// Black and white columns 4 points wide, drawn by one Canvas.
@MainActor
private var columns: some View {
    Canvas { c, s in
        for i in stride(from: 0, to: Int(s.width), by: 8) {
            c.fill(Path(CGRect(x: CGFloat(i), y: 0, width: 4, height: s.height)), with: .color(.white))
        }
    }.background(Color.black).frame(width: 96, height: 40)
}

@MainActor
private var dark: some View { Color(white: 0.08).frame(width: 120, height: 120) }

@MainActor
private var grey: some View { Color(white: 0.5).frame(width: 96, height: 40) }

@MainActor
@Suite struct HoloLinesTests {
    @Test func zeroLeavesTheContentAlone() throws {
        let plain = try #require(render(dark, nil))
        #expect(try #require(render(dark, .holoLines(intensity: 0))).bytes == plain.bytes)
    }

    /// Bright rings with dark gaps between them, so a row through the center alternates.
    @Test func drawsFineRingsAroundTheLight() throws {
        let p = try #require(render(dark, .holoLines(spacing: 6, intensity: 1)))
        let row = (30..<90).map { lum(pixel(p, $0, 60)) }
        let base = lum(pixel(try #require(render(dark, nil)), 60, 60))
        #expect(row.max()! > base + 60)
        #expect(row.min()! < base + 12)
        let flips = zip(row, row.dropFirst()).filter { ($0 > base + 30) != ($1 > base + 30) }.count
        #expect(flips >= 6)
    }

    @Test func ringsAreColoredAndFollowTheLight() throws {
        let p = try #require(render(dark, .holoLines(intensity: 1)))
        let colors = Set((0..<60).map { i -> Int in let c = pixel(p, 60, i * 2); return c[0] > c[2] ? 0 : 1 })
        #expect(colors.count == 2)
        #expect(try #require(render(dark, .holoLines(intensity: 1), XeerpeContext(tilt: CGPoint(x: 0.8, y: 0.4)))).bytes != p.bytes)
    }

    /// A square in one corner, clear elsewhere: the rings light the square and
    /// leave the clear part clear. The square makes the renderer draw for real.
    @Test func clearStaysClear() throws {
        let corner = Canvas { c, _ in c.fill(Path(CGRect(x: 0, y: 0, width: 10, height: 10)), with: .color(white: 0.08)) }
            .frame(width: 40, height: 40)
        let p = try #require(render(corner, .holoLines(intensity: 1)))
        #expect(pixel(p, 5, 5)[3] == 255)
        for (x, y) in [(20, 20), (35, 5), (5, 35), (35, 35)] { #expect(pixel(p, x, y)[3] == 0) }
    }
}

@MainActor
@Suite struct FlowLinesTests {
    let size = CGSize(width: 200, height: 120)

    /// Each line keeps to its own band, so lines never cross.
    @Test func linesStayInTheirOwnBand() {
        for t in [0.0, 0.7, 13.2] {
            let all = (0..<10).map { Xeerpe.flowLine($0, of: 10, size: size, time: t) }
            for (k, line) in all.enumerated() {
                let band = size.height / 10
                #expect(line.allSatisfy { $0.y > band * Double(k) && $0.y < band * Double(k + 1) })
                #expect(line.first!.x <= 0 && line.last!.x >= size.width)
            }
        }
    }

    @Test func linesMoveWithTimeAndWave() {
        let a = Xeerpe.flowLine(3, of: 10, size: size, time: 0), b = Xeerpe.flowLine(3, of: 10, size: size, time: 1)
        #expect(zip(a, b).contains { abs($0.y - $1.y) > 0.5 })
        #expect(a.map(\.y).max()! - a.map(\.y).min()! > 2)
    }

    @Test func badInputIsSafe() {
        #expect(Xeerpe.flowLine(0, of: 0, size: size, time: 0).isEmpty)
        #expect(Xeerpe.flowLine(0, of: 4, size: .zero, time: 0).isEmpty)
        #expect(Xeerpe.flowLine(0, of: 4, size: size, time: .nan).allSatisfy { $0.y.isFinite })
    }

    @Test func stillLinesScheduleNoFrames() {
        #expect(XeerpeEffect.flowLines(speed: 0).inputs.isEmpty)
        #expect(XeerpeEffect.flowLines().inputs == .time)
    }

    @Test func staysInsideItsShape() throws {
        let p = try #require(render(Color.clear.frame(width: 120, height: 80), .flowLines([.white], lines: 40, speed: 0, width: 3, in: Circle())))
        for (x, y) in [(2, 2), (117, 2), (2, 77), (117, 77)] { #expect(pixel(p, x, y)[3] == 0) }
        #expect((0..<80).contains { pixel(p, 60, $0)[3] > 100 })
    }

    @Test func drawsBehindTheContent() throws {
        let p = try #require(render(Color.clear.frame(width: 120, height: 80), .flowLines([.white], lines: 8, speed: 0, width: 2)))
        #expect((0..<80).contains { pixel(p, 60, $0)[3] > 100 })
        let red = Color.red.frame(width: 120, height: 80)
        let plain = try #require(render(red, nil)), solid = try #require(render(red, .flowLines([.white], lines: 8, speed: 0, width: 2)))
        #expect(solid.bytes == plain.bytes)
    }
}

@MainActor
@Suite struct ReededTests {
    @Test func zeroLeavesTheContentAlone() throws {
        let plain = try #require(render(columns, nil))
        for a in [0.0, -1, .nan] { #expect(try #require(render(columns, .reeded(.constant(a)))).bytes == plain.bytes) }
    }

    @Test func ribsRepeatEveryWidth() throws {
        let p = try #require(render(grey, .reeded(width: 12)))
        for x in 0..<60 { #expect(pixel(p, x, 20) == pixel(p, x + 12, 20)) }
        #expect(Set((0..<12).map { lum(pixel(p, $0, 20)) }).count > 2)
    }

    /// The outline stays the content's own: a disc keeps its clear corners and fills its inside
    /// (edge pixels may differ by a step or two of antialiasing).
    @Test func theOutlineStaysTheContents() throws {
        let disc = Canvas { c, _ in c.fill(Path(ellipseIn: CGRect(x: 0, y: 0, width: 80, height: 80)), with: .color(.white)) }
            .frame(width: 80, height: 80)
        let plain = try #require(render(disc, nil)), p = try #require(render(disc, .reeded(width: 20)))
        for y in stride(from: 0, to: 80, by: 3) {
            for x in stride(from: 0, to: 80, by: 3) { #expect(abs(Int(pixel(p, x, y)[3]) - Int(pixel(plain, x, y)[3])) <= 3) }
        }
    }

    @Test func eachRibRefractsTheContent() throws {
        let ramp = Canvas { c, s in
            for i in 0..<Int(s.width) { c.fill(Path(CGRect(x: CGFloat(i), y: 0, width: 1, height: s.height)), with: .color(white: Double(i) / s.width)) }
        }.frame(width: 96, height: 40)
        let plain = try #require(render(ramp, nil)), p = try #require(render(ramp, .reeded(width: 12)))
        #expect((0..<96).contains { pixel(p, $0, 20) != pixel(plain, $0, 20) })
        #expect(pixel(p, 50, 0)[3] == 255)
    }
}

@MainActor
@Suite struct SwirlTests {
    @Test func zeroLeavesTheContentAlone() throws {
        let plain = try #require(render(columns, nil))
        for a in [0.0, .nan] { #expect(try #require(render(columns, .swirl(.constant(a)))).bytes == plain.bytes) }
    }

    /// The middle turns; the corners, outside the radius, stay put.
    @Test func turnsTheMiddleAndLeavesTheRim() throws {
        let plain = try #require(render(columns, nil)), p = try #require(render(columns, .swirl(3, radius: 20)))
        #expect((40..<56).contains { pixel(p, $0, 14) != pixel(plain, $0, 14) })
        for (x, y) in [(1, 1), (94, 38), (2, 37)] { #expect(pixel(p, x, y) == pixel(plain, x, y)) }
    }

    /// The turn dies out toward the radius, so there is no seam at its edge.
    @Test func theTurnFadesToTheRadius() throws {
        let plain = try #require(render(columns, nil)), p = try #require(render(columns, .swirl(3, radius: 20)))
        for x in [29, 30, 66, 67] { #expect(pixel(p, x, 20) == pixel(plain, x, 20)) }
    }
}

@MainActor
@Suite struct ShatterTests {
    @Test func zeroLeavesTheContentAlone() throws {
        let plain = try #require(render(columns, nil))
        for a in [0.0, -1, .nan] { #expect(try #require(render(columns, .shatter(progress: .constant(a)))).bytes == plain.bytes) }
    }

    @Test func oneLeavesNothing() throws {
        let p = try #require(render(grey, .shatter(progress: 1)))
        for x in stride(from: 0, to: 96, by: 7) { for y in stride(from: 0, to: 40, by: 5) { #expect(pixel(p, x, y)[3] == 0) } }
    }

    /// Halfway, tiles shrink apart: their seams open while their middles stay.
    @Test func tilesShrinkApartAndFade() throws {
        let p = try #require(render(grey, .shatter(progress: 0.7, cell: 10, distance: 0)))
        let seams = (0..<9).map { pixel(p, $0 * 10, 25)[3] }, middles = (0..<9).map { pixel(p, $0 * 10 + 5, 25)[3] }
        #expect(seams.allSatisfy { $0 == 0 })
        #expect(middles.contains { $0 > 0 && $0 < 255 })
    }

    /// Tiles fall: white tiles from the top half land over the black bottom half.
    @Test func tilesFallDown() throws {
        let halves = Canvas { c, s in
            c.fill(Path(CGRect(x: 0, y: 0, width: s.width, height: s.height / 2)), with: .color(.white))
            c.fill(Path(CGRect(x: 0, y: s.height / 2, width: s.width, height: s.height / 2)), with: .color(.black))
        }.frame(width: 96, height: 40)
        let p = try #require(render(halves, .shatter(progress: 0.6, cell: 8, distance: 30)))
        #expect((0..<12).contains { col in (22..<40).contains { lum(pixel(p, col * 8 + 4, $0)) > 60 } })
        #expect(XeerpeEffect.shatter(progress: .hover(from: 0, to: 1)).inputs == .hover)
    }
}

@MainActor
@Suite struct ReflectionTests {
    func shot(_ e: XeerpeEffect) throws -> (bytes: [UInt8], row: Int) {
        let v = XeerpeChain([e]).render(AnyView(Color.red.frame(width: 40, height: 40)))
            .frame(width: 40, height: 100, alignment: .top)
        let r = ImageRenderer(content: v)
        r.scale = 1
        let cg = try #require(r.cgImage)
        let d = try #require(cg.dataProvider?.data)
        return (Array(UnsafeBufferPointer(start: CFDataGetBytePtr(d), count: CFDataGetLength(d))), cg.bytesPerRow)
    }

    /// A faint copy right below, fading out before its own length ends.
    @Test func aFadingCopyBelow() throws {
        let p = try shot(.reflection(gap: 4, length: 0.5, opacity: 0.4, blur: 0))
        #expect(pixel(p, 20, 20)[3] == 255)
        let near = pixel(p, 20, 46)
        #expect(near[3] > 40 && near[3] < 120 && near[0] > near[1])
        #expect(pixel(p, 20, 41)[3] == 0)
        #expect(pixel(p, 20, 70)[3] == 0)
        #expect(pixel(p, 20, 50)[3] < near[3])
    }

    @Test func zeroOpacityDrawsNothing() throws {
        let p = try shot(.reflection(opacity: 0))
        #expect((41..<100).allSatisfy { pixel(p, 20, $0)[3] == 0 })
    }
}

@MainActor
@Suite struct LineworkPresetTests {
    @Test func presetsChainTheirAtoms() {
        #expect(XeerpeChain.holographic().effects.map(\.name) == ["holo", "holoLines"])
        #expect(XeerpeChain.linework().effects.map(\.name) == ["flowLines", "liquid", "grain"])
        #expect(XeerpeChain.fluted().effects.map(\.name) == ["liquid", "reeded"])
        for c in [XeerpeChain.holographic(), .linework(), .fluted()] { #expect(c.conflicts.isEmpty) }
    }
}
#endif
