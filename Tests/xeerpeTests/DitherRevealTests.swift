import SwiftUI
import Testing
@testable import xeerpe

#if os(macOS)
@MainActor
@Suite struct DitherRevealTests {
    func view(_ style: XeerpeReveal, _ p: Double) -> some View {
        XeerpeChain.reveal(style, progress: p, glow: .clear)
            .render(AnyView(Color.red.frame(width: 100, height: 100)), context: XeerpeContext())
    }

    @Test func hiddenAtZeroAndShownAtOne() {
        for style in [XeerpeReveal.dither(), .dither(angle: 90, cell: 4), .dither(angle: 225, cell: 12, spread: 1)] {
            for (x, y) in [(5, 5), (50, 50), (95, 95), (5, 95), (95, 5)] {
                #expect(alphaAt(view(style, 0), x: x, y: y) == 0)
                #expect(alphaAt(view(style, 1), x: x, y: y) > 250)
            }
        }
    }

    @Test func sweepsAlongItsAngle() {
        let v = view(.dither(angle: 0, cell: 5, spread: 0.2), 0.5)
        #expect(alphaAt(v, x: 5, y: 50) > 250)
        #expect(alphaAt(v, x: 95, y: 50) == 0)
    }

    /// Every pixel of one cell is shown or hidden together.
    @Test func cellsAreWholeAtTheEdge() {
        let v = view(.dither(angle: 0, cell: 10, spread: 1), 0.5)
        for cell in 0..<10 {
            let first = alphaAt(v, x: cell * 10 + 1, y: 44)
            #expect(alphaAt(v, x: cell * 10 + 8, y: 47) == first)
        }
    }

    @Test func coverageNeverShrinks() {
        var last = -1.0
        for p in stride(from: 0.0, through: 1.0, by: 0.2) {
            let v = view(.dither(cell: 6), p)
            var sum = 0.0
            for x in stride(from: 3, to: 100, by: 12) { for y in stride(from: 3, to: 100, by: 12) { sum += Double(alphaAt(v, x: x, y: y)) } }
            #expect(sum >= last - 1)
            last = sum
        }
    }

    @Test func worksAsATransition() {
        _ = Text("x").transition(.xeerpe(.dither(cell: 8)))
    }
}
#endif
