import SwiftUI
import Testing
@testable import xeerpe

#if !os(watchOS)
@MainActor
private func solid(_ color: Color, _ side: CGFloat = 40) -> some View { color.frame(width: side, height: side) }

/// Black and white stripes 3 points wide, as in the pixelate tests.
@MainActor
private var stripes: some View {
    HStack(spacing: 0) { ForEach(0..<40) { i in (i.isMultiple(of: 2) ? Color.black : Color.white).frame(width: 3) } }.frame(height: 40)
}

private func bright(_ px: [UInt8]) -> Bool { px[0] > 200 && px[1] > 200 && px[2] > 200 }
private func dark(_ px: [UInt8]) -> Bool { px[0] < 50 && px[1] < 50 && px[2] < 50 }

private let pureRed = Color(.sRGB, red: 1, green: 0, blue: 0)
private let pureBlue = Color(.sRGB, red: 0, green: 0, blue: 1)

@MainActor
@Suite struct CellsTests {
    @Test func sizeOfOneOrLessLeavesTheContentAlone() throws {
        let plain = try #require(render(stripes, nil))
        for size in [1.0, 0, -4, .nan] {
            #expect(try #require(render(stripes, .cells(.square, size: .constant(size)))).bytes == plain.bytes)
        }
    }

    /// Full squares with no gap are cells of one color each, taken from the
    /// content at the cell's center.
    @Test func fullSquaresFillEachCellWithOneColor() throws {
        let p = try #require(render(stripes, .cells(.square, size: 10, scale: .full, gap: 0)))
        #expect(pixel(p, 41, 2) == pixel(p, 48, 8))
        #expect(pixel(p, 41, 2) == pixel(p, 44, 5))
        #expect(pixel(p, 41, 2) != pixel(p, 51, 2))
    }

    @Test func theGapShowsTheBackgroundBetweenCells() throws {
        let p = try #require(render(solid(.white), .cells(.square, size: 10, scale: .full, gap: 0.4, background: .black)))
        #expect(bright(pixel(p, 15, 15)))
        #expect(dark(pixel(p, 10, 10)))
        #expect(dark(pixel(p, 19, 15)))
    }

    /// By brightness, white content gets full dots and black content none.
    @Test func dotsGrowWithBrightness() throws {
        let lit = try #require(render(solid(.white), .cells(.dot, size: 10, background: .black)))
        #expect(bright(pixel(lit, 15, 15)))
        #expect(dark(pixel(lit, 10, 10)))
        let unlit = try #require(render(solid(.black), .cells(.dot, size: 10, background: pureRed)))
        let c = pixel(unlit, 15, 15)
        #expect(c[0] > 200 && c[1] < 50)
    }

    @Test func darknessTurnsTheScaleAround() throws {
        let p = try #require(render(solid(.black), .cells(.dot, size: 10, scale: .darkness, background: .white)))
        #expect(dark(pixel(p, 15, 15)))
        #expect(bright(pixel(p, 10, 10)))
        let none = try #require(render(solid(.white), .cells(.dot, size: 10, scale: .darkness, background: .black)))
        #expect(dark(pixel(none, 15, 15)))
    }

    /// A palette replaces the content's color: dark cells take the first
    /// color, bright ones the last.
    @Test func thePaletteMapsBrightness() throws {
        let palette = [pureRed, pureBlue]
        let hi = pixel(try #require(render(solid(.white), .cells(.square, size: 10, scale: .full, palette: palette))), 15, 15)
        let lo = pixel(try #require(render(solid(.black), .cells(.square, size: 10, scale: .full, palette: palette))), 15, 15)
        #expect(hi[2] > 200 && hi[0] < 50)
        #expect(lo[0] > 200 && lo[2] < 50)
    }

    @Test func aRingIsHollow() throws {
        let p = try #require(render(solid(.white), .cells(.ring, size: 20, scale: .full, background: .black)))
        #expect(dark(pixel(p, 10, 10)))
        #expect(bright(pixel(p, 10 + 7, 10)) || bright(pixel(p, 10 + 8, 10)))
    }

    /// A block is a square raised off the view: its side faces show below
    /// and to the right of the top face, darker than it.
    @Test func aBlockShowsDarkerSidesBelowAndRight() throws {
        let p = try #require(render(solid(.white), .cells(.block, size: 20, scale: .full, gap: 0.4, depth: 0.2, background: .black)))
        let top = pixel(p, 10, 10), side = pixel(p, 17, 17), above = pixel(p, 10, 2)
        #expect(bright(top))
        #expect(!dark(side) && !bright(side))
        #expect(dark(above))
    }

    /// Glyph cells pick their mark by value: nothing at 0, a filled square
    /// at full value, smaller or hollow marks between, a different one for
    /// clearly different values.
    @Test func glyphsChangeWithTheValue() throws {
        func ink(_ grey: Double) throws -> [Bool] {
            let p = try #require(render(solid(Color(white: grey)), .cells(.glyphs, size: 20, background: .black)))
            return (0..<20).flatMap { y in (0..<20).map { x in pixel(p, 20 + x, 20 + y)[0] > 8 } }
        }
        func share(_ m: [Bool]) -> Double { Double(m.filter { $0 }.count) / Double(m.count) }
        #expect(share(try ink(0)) == 0)
        #expect(share(try ink(1)) > 0.55)
        let mid = try ink(0.5), low = try ink(0.25)
        #expect(share(mid) > 0.03 && share(mid) < 0.55)
        #expect(share(low) > 0.01 && share(low) < 0.55)
        #expect(mid != low)
    }

    /// `aspect` makes cells taller than wide: with 2, one cell reaches from
    /// the white top down past the point where square cells turn black.
    @Test func aspectStretchesTheCells() throws {
        let split = VStack(spacing: 0) { Color.white.frame(height: 15); Color.black.frame(height: 25) }.frame(width: 40, height: 40)
        let square = try #require(render(split, .cells(.square, size: 10, scale: .full, gap: 0)))
        let tall = try #require(render(split, .cells(.square, size: 10, aspect: 2, scale: .full, gap: 0)))
        #expect(dark(pixel(square, 5, 12)))
        #expect(bright(pixel(tall, 5, 12)))
        #expect(pixel(tall, 5, 2) == pixel(tall, 5, 18))
    }

    @Test func itIsOneEffectOnTheContent() {
        let e = XeerpeChain { .cells() }.effects
        #expect(e.map(\.name) == ["cells"])
        #expect(e.first?.slot == .content)
        #expect(e.first?.claims == [.cells])
    }
}

@MainActor
@Suite struct FlowFieldTests {
    private func lines(_ field: XeerpeField, colors: [Color] = [.white], lines: Int = 12, dash: Double = 1, speed: Double = 0, time: Double = 0) throws -> (bytes: [UInt8], row: Int) {
        try #require(render(Color.clear.frame(width: 120, height: 120),
                            .flowField(field, colors: colors, lines: lines, width: 2, dash: dash, speed: speed, background: .black),
                            XeerpeContext(time: time, size: CGSize(width: 120, height: 120))))
    }

    private func crossings(_ p: (bytes: [UInt8], row: Int), y: Int) -> Int {
        var n = 0, was = bright(pixel(p, 0, y)) || pixel(p, 0, y)[0] > 120
        for x in 1..<120 {
            let now = pixel(p, x, y)[0] > 120
            if now != was { n += 1 }
            was = now
        }
        return n
    }

    @Test func everyFieldDrawsLinesOverItsBackground() throws {
        for field in [XeerpeField.swirl(), .dipole(), .noise()] {
            let p = try lines(field)
            let row = (0..<120).flatMap { x in [pixel(p, x, 30), pixel(p, x, 60), pixel(p, x, 90)] }
            #expect(row.contains { $0[0] > 150 })
            #expect(row.contains { dark($0) })
        }
    }

    @Test func moreLinesCrossARowMoreOften() throws {
        for field in [XeerpeField.swirl(), .dipole()] {
            let few = try lines(field, lines: 6), many = try lines(field, lines: 30)
            #expect(crossings(many, y: 30) > crossings(few, y: 30))
        }
    }

    /// The default dipole has its poles one above the other, so the lines
    /// mirror across the vertical middle.
    @Test func theDipoleIsMirroredLeftToRight() throws {
        let p = try lines(.dipole(), lines: 10)
        var off = 0
        for y in stride(from: 5, to: 120, by: 9) {
            for x in stride(from: 3, to: 60, by: 7) where abs(Int(pixel(p, x, y)[0]) - Int(pixel(p, 119 - x, y)[0])) > 90 { off += 1 }
        }
        #expect(off <= 3)
    }

    @Test func linesTakeTheColorsInTurn() throws {
        let p = try lines(.swirl(), colors: [pureRed, pureBlue], lines: 12)
        let px = (0..<120).flatMap { x in stride(from: 0, to: 120, by: 4).map { pixel(p, x, $0) } }
        #expect(px.contains { $0[0] > 150 && $0[2] < 80 })
        #expect(px.contains { $0[2] > 150 && $0[0] < 80 })
    }

    @Test func itHoldsStillAtSpeedZeroAndMovesOtherwise() throws {
        #expect(try lines(.swirl(), dash: 0.5, time: 0).bytes == lines(.swirl(), dash: 0.5, time: 3).bytes)
        #expect(try lines(.swirl(), dash: 0.5, speed: 1, time: 0).bytes != lines(.swirl(), dash: 0.5, speed: 1, time: 0.7).bytes)
        #expect(try lines(.noise(), speed: 1, time: 0).bytes != lines(.noise(), speed: 1, time: 2).bytes)
    }

    @Test func dashesLeaveGapsAlongTheLines() throws {
        let solidLines = try lines(.swirl(), dash: 1), dashed = try lines(.swirl(), dash: 0.4)
        func lit(_ p: (bytes: [UInt8], row: Int)) -> Int {
            (0..<120).reduce(0) { n, x in n + stride(from: 0, to: 120, by: 2).filter { pixel(p, x, $0)[0] > 120 }.count }
        }
        #expect(lit(dashed) < lit(solidLines) * 8 / 10)
    }

    @Test func itIsOneBackgroundEffect() {
        let e = XeerpeChain { .flowField() }.effects
        #expect(e.map(\.name) == ["flowField"])
        #expect(e.first?.slot == .background)
        #expect(e.first?.claims == [.backgroundFill])
        #expect(XeerpeChain { .flowField(speed: 0) }.effects.first?.inputs.contains(.time) == false)
        #expect(XeerpeChain { .flowField(speed: 1) }.effects.first?.inputs.contains(.time) == true)
    }
}
#endif
