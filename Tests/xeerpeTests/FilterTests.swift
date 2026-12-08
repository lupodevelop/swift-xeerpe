import SwiftUI
import Testing
@testable import xeerpe

#if os(macOS)
// Test content is drawn by one Canvas: side by side SwiftUI views leave a
// seam in the layer that layer shaders sample.

/// Dark grey left half, light grey right half, mid tones so a filter can
/// push them either way.
@MainActor
private var halves: some View {
    Canvas { c, s in
        c.fill(Path(CGRect(x: 0, y: 0, width: s.width / 2, height: s.height)), with: .color(white: 0.3))
        c.fill(Path(CGRect(x: s.width / 2, y: 0, width: s.width / 2, height: s.height)), with: .color(white: 0.7))
    }.frame(width: 100, height: 40)
}

/// Top half red, bottom half blue, 101 points square so its center falls on a pixel.
@MainActor
private var redOverBlue: some View {
    Canvas { c, s in
        c.fill(Path(CGRect(x: 0, y: 0, width: s.width, height: s.height / 2)), with: .color(.red))
        c.fill(Path(CGRect(x: 0, y: s.height / 2, width: s.width, height: s.height / 2)), with: .color(.blue))
    }.frame(width: 101, height: 101)
}

@MainActor
@Suite struct SharpenTests {
    @Test func zeroLeavesTheContentAlone() throws {
        let plain = try #require(render(halves, nil))
        for a in [0.0, -1, .nan] {
            #expect(try #require(render(halves, .sharpen(.constant(a)))).bytes == plain.bytes)
        }
    }

    @Test func edgesGainContrast() throws {
        let plain = try #require(render(halves, nil)), s = try #require(render(halves, .sharpen(1)))
        // x 49 is the last dark pixel, x 50 the first light one.
        #expect(pixel(s, 49, 20)[0] < pixel(plain, 49, 20)[0])
        #expect(pixel(s, 50, 20)[0] > pixel(plain, 50, 20)[0])
        #expect(pixel(s, 10, 20) == pixel(plain, 10, 20))
    }
}

@MainActor
@Suite struct SketchTests {
    @Test func flatAreasArePaperAndEdgesAreInk() throws {
        let p = try #require(render(halves, .sketch(ink: .black, paper: .white)))
        #expect(pixel(p, 20, 20)[0] > 240)
        let edge = min(pixel(p, 49, 20)[0], pixel(p, 50, 20)[0])
        #expect(edge < 160)
    }
}

@MainActor
@Suite struct KaleidoscopeTests {
    @Test func fewerThanTwoSegmentsLeaveTheContentAlone() throws {
        let plain = try #require(render(redOverBlue, nil))
        for n in [0, 1, -3] {
            #expect(try #require(render(redOverBlue, .kaleidoscope(segments: n))).bytes == plain.bytes)
        }
    }

    /// Each wedge is mirrored about its axis; with no turn the first axis is
    /// horizontal, so the picture is symmetric top to bottom.
    @Test func mirroredAboutTheAxis() throws {
        let p = try #require(render(redOverBlue, .kaleidoscope(segments: 6)))
        let plain = try #require(render(redOverBlue, nil))
        // Above the axis the plain picture is red; folded, it repeats what lies below.
        #expect(pixel(p, 70, 38) != pixel(plain, 70, 38))
        for (x, dy) in [(70, 12), (80, 25), (90, 6)] {
            #expect(pixel(p, x, 50 - dy) == pixel(p, x, 50 + dy))
        }
    }
}

@MainActor
@Suite struct ChromaticTests {
    private var square: some View {
        Color.black.frame(width: 100, height: 100).overlay(Color.white.frame(width: 60, height: 60))
    }

    @Test func zeroLeavesTheContentAlone() throws {
        let plain = try #require(render(square, nil))
        #expect(try #require(render(square, .chromatic(0))).bytes == plain.bytes)
    }

    @Test func fringesGrowTowardTheEdgesNotTheCenter() throws {
        let p = try #require(render(square, .chromatic(8)))
        let center = pixel(p, 50, 50)
        #expect(center[0] == center[2])
        // Left edge of the white square: red and blue land on different sides.
        let fringe = (14..<26).map { pixel(p, $0, 50) }
        #expect(fringe.contains { abs(Int($0[0]) - Int($0[2])) > 60 })
    }

    /// The split stays inside the content: a disc keeps its clear corners.
    @Test func theOutlineStaysTheContents() throws {
        let disc = Canvas { c, _ in c.fill(Path(ellipseIn: CGRect(x: 10, y: 10, width: 60, height: 60)), with: .color(.white)) }
            .frame(width: 80, height: 80)
        let p = try #require(render(disc, .chromatic(12)))
        for (x, y) in [(4, 4), (75, 75), (4, 75), (12, 12)] { #expect(pixel(p, x, y)[3] == 0) }
    }

    @Test func constantInputsScheduleNoFrames() {
        for e in [XeerpeEffect.chromatic(4), .sharpen(1), .sketch(), .kaleidoscope(segments: 6)] {
            #expect(!e.inputs.contains(.time))
        }
    }
}
#endif
