import SwiftUI
import Testing
@testable import xeerpe

@Suite struct VoiceWaveTests {
    @Test func silenceIsAFlatLine() {
        let h = Xeerpe.voiceHeights(count: 40, level: 0, time: 3)
        #expect(h.count == 40)
        #expect(h.allSatisfy { $0 >= 0 && $0 <= 0.08 })
    }

    @Test func loudnessRaisesTheMiddleMoreThanTheEnds() {
        let h = Xeerpe.voiceHeights(count: 41, level: 1, time: 1.3)
        #expect(h.allSatisfy { $0 >= 0 && $0 <= 1 })
        #expect((h.max() ?? 0) > 0.6)
        #expect(h[0] < 0.2 && h[40] < 0.2)
    }

    @Test func itMovesWithTime() {
        #expect(Xeerpe.voiceHeights(count: 30, level: 0.7, time: 0) != Xeerpe.voiceHeights(count: 30, level: 0.7, time: 0.4))
    }

    @Test func badInputIsSafe() {
        #expect(Xeerpe.voiceHeights(count: 0, level: 1, time: 0).isEmpty)
        #expect(Xeerpe.voiceHeights(count: 10, level: .nan, time: .infinity).allSatisfy { $0.isFinite && $0 >= 0 && $0 <= 1 })
    }

    @MainActor
    @Test func readsTimeAndItsLevel() {
        let e = XeerpeEffect.voiceWave(level: .hover(from: 0, to: 1))
        #expect(e.inputs.isSuperset(of: [.time, .hover]))
        #expect(e.claims == [.voiceWave])
    }
}

@MainActor
@Suite struct PaperPresetTests {
    @Test func presetsNameTheirPiecesAndDoNotConflict() {
        #expect(XeerpeChain.paper().effects.map(\.name) == ["crumple", "grade", "grain"])
        #expect(XeerpeChain.sketchbook().effects.map(\.name) == ["sketch", "grain", "vignette"])
        #expect(XeerpeChain.toyCamera().effects.map(\.name) == ["grade", "chromatic", "vignette", "grain"])
        #expect(XeerpeChain.progressiveLoad(progress: 0.5).effects.map(\.name) == ["pixelate", "colorDither"])
        for c in [XeerpeChain.paper(), .sketchbook(), .toyCamera(), .progressiveLoad(progress: 0.5)] { #expect(c.conflicts.isEmpty) }
    }

    @Test func progressiveLoadReadsOnlyItsProgress() {
        #expect(XeerpeChain.progressiveLoad(progress: .hover(from: 0, to: 1)).inputs == .hover)
    }
}

#if os(macOS)
@MainActor
private var flat: some View {
    Canvas { c, s in c.fill(Path(CGRect(origin: .zero, size: s)), with: .color(Color(red: 0.8, green: 0.75, blue: 0.7))) }
        .frame(width: 80, height: 80)
}

@MainActor
private var disc: some View {
    Canvas { c, _ in c.fill(Path(ellipseIn: CGRect(x: 20, y: 20, width: 40, height: 40)), with: .color(.white)) }
        .frame(width: 80, height: 80)
}

@MainActor
private func spread(_ p: (bytes: [UInt8], row: Int)) -> Int {
    var lo = 255, hi = 0
    for x in stride(from: 4, to: 76, by: 3) { for y in stride(from: 4, to: 76, by: 3) { let v = Int(pixel(p, x, y)[0]); lo = min(lo, v); hi = max(hi, v) } }
    return hi - lo
}

@MainActor
@Suite struct CrumpleTests {
    @Test func flatPaperIsLeftAlone() throws {
        let plain = try #require(render(flat, nil))
        for a in [0.0, -1, .nan] { #expect(try #require(render(flat, .crumple(.constant(a)))).bytes == plain.bytes) }
    }

    @Test func creasesShadeTheFacetsMoreTheMoreItIsCrumpled() throws {
        let soft = try #require(render(flat, .crumple(0.3))), hard = try #require(render(flat, .crumple(1)))
        #expect(spread(hard) > 40)
        #expect(spread(hard) > spread(soft))
    }

    @Test func nothingIsDrawnWhereTheContentIsClear() throws {
        let p = try #require(render(disc, .crumple(1)))
        for (x, y) in [(2, 2), (77, 77), (5, 40)] { #expect(pixel(p, x, y)[3] == 0) }
    }
}

@MainActor
@Suite struct ColorDitherAmountTests {
    @Test func zeroAmountLeavesTheContentAlone() throws {
        let plain = try #require(render(flat, nil))
        #expect(try #require(render(flat, .colorDither(levels: 2, amount: 0))).bytes == plain.bytes)
    }

    @Test func progressiveLoadIsThePhotoWhenDone() throws {
        let plain = try #require(render(flat, nil))
        let done = XeerpeChain.progressiveLoad(progress: 1).render(AnyView(flat), context: XeerpeContext())
        let r = ImageRenderer(content: done); r.scale = 1
        let cg = try #require(r.cgImage)
        let d = try #require(cg.dataProvider?.data)
        #expect(Array(UnsafeBufferPointer(start: CFDataGetBytePtr(d), count: CFDataGetLength(d))) == plain.bytes)
    }
}
#endif
