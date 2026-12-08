#if os(macOS)
import SwiftUI
import xeerpe

// Photo looks: an editor with a filter strip, the filters, the film look
// built one piece at a time, a print that unfolds, and the same photo
// through other screens.

@MainActor
struct FilmDemo: View {
    private let grade = XeerpeChain { .grade(contrast: 0.1, warmth: 0.2, fade: 0.2) }
    private var halation: XeerpeChain { grade.halation(intensity: 0.9) }
    private var leak: XeerpeChain { halation.lightLeak() }
    private var grain: XeerpeChain { leak.grain(0.25) }

    /// One step: this chain against the one before it, split by a handle,
    /// with what to look for.
    private func stage(_ title: String, _ look: String, _ code: String, before: XeerpeChain, after: XeerpeChain) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Compare(before: photo().xeerpe(before), after: photo().xeerpe(after)).frame(height: 170).clipShape(tile)
            Text(title).font(.system(.headline, design: .rounded)).foregroundStyle(.white)
            Text(look).font(.callout).foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
            CodeView(code)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Film, piece by piece", "Each photo shows one step: left of the line the step before, right of it the step added. Drag the line to compare.")
            HStack(alignment: .top, spacing: 14) {
                stage("1 · Grade", "Warmer colors, blacks lifted to grey, a touch more contrast.",
                      "photo.xeerpe { .grade(contrast: 0.1, warmth: 0.2, fade: 0.2) }", before: XeerpeChain(), after: grade)
                stage("2 · Halation", "A red glow where the bright sun meets the mountains.", "+ .halation(intensity: 0.9)", before: grade, after: halation)
                stage("3 · Light leak", "Warm light bleeding in from the left and right edges, drifting slowly.", "+ .lightLeak()", before: halation, after: leak)
            }
            HStack(alignment: .top, spacing: 14) {
                stage("4 · Grain", "Fine specks that move like running film, strongest in the mid-tones.", "+ .grain(0.25)", before: leak, after: grain)
                stage("The preset", "The same kind of chain in one call, against the original.", "photo.xeerpe(.film())", before: XeerpeChain(), after: .film())
                stage("Edit the preset", "The film preset with its light leak taken out, against the full preset.",
                      "photo.xeerpe(.film().without(.lightLeak))", before: .film(), after: .film().without(.lightLeak))
            }
            HStack(alignment: .top, spacing: 14) {
                step("photo.xeerpe(.polaroid()), in a paper frame") {
                    VStack(spacing: 8) {
                        photo(height: 150).xeerpe(.polaroid())
                        Text("Dolomites, '98").font(.system(.callout, design: .serif).italic()).foregroundStyle(Color(white: 0.25))
                    }
                    .padding(10).padding(.bottom, 4)
                    .background(Color(red: 0.97, green: 0.96, blue: 0.92), in: RoundedRectangle(cornerRadius: 4))
                    .rotationEffect(.degrees(-2))
                }
                step("photo.xeerpe(.duotone()\n    .replacing(.colorMap, with: .gradientMap(\n        [.indigo, .orange], amount: .hover(from: 1, to: 0))))") {
                    VStack(alignment: .leading, spacing: 8) {
                        photo().xeerpe(.duotone().replacing(.colorMap, with: .gradientMap([.indigo, .orange], amount: .hover(from: 1, to: 0))))
                        Text("A duotone in other inks that fades to the original under the pointer.").font(.callout).foregroundStyle(.white.opacity(0.6))
                    }
                }
            }
        }
    }
}

/// A filter strip under a large photo, as in a photo app. Each look has a
/// name and one line on what it does; the line on the photo compares it with
/// the original.
@MainActor
struct PhotoEditor: View {
    private struct Look { let name: String, does: String, code: String, chain: XeerpeChain }
    private let looks = [
        Look(name: "Original", does: "The photo as it is.", code: "photo", chain: XeerpeChain()),
        Look(name: "Cinematic", does: "Teal shadows, warm highlights, more contrast, dark corners: the blockbuster look.",
             code: "photo.xeerpe(.cinematic())", chain: .cinematic()),
        Look(name: "Film", does: "A warm faded grade, a red glow around the sun, a light leak, grain, dark corners.",
             code: "photo.xeerpe(.film())", chain: .film()),
        Look(name: "Polaroid", does: "Warm and washed out, soft contrast, fine grain: an instant photo.",
             code: "photo.xeerpe(.polaroid())", chain: .polaroid()),
        Look(name: "Noir", does: "Black and white with hard contrast, heavy grain and deep corners.",
             code: "photo.xeerpe(.noir())", chain: .noir()),
        Look(name: "Duotone", does: "Only two inks: the shadows indigo, the lights pink.",
             code: "photo.xeerpe(.duotone())", chain: .duotone()),
        Look(name: "Sketch", does: "A pencil drawing: dark lines where the photo changes, paper where it is flat.",
             code: "photo.xeerpe { .sketch() }", chain: XeerpeChain { .sketch() }),
        Look(name: "Crisp", does: "Sharper detail along every edge.",
             code: "photo.xeerpe { .sharpen(1.5) }", chain: XeerpeChain { .sharpen(1.5) }),
        Look(name: "Toy lens", does: "Red and blue split toward the edges, dark corners: a cheap plastic lens.",
             code: "photo.xeerpe { .chromatic(6).vignette(0.5) }", chain: XeerpeChain { .chromatic(6).vignette(0.5) }),
        Look(name: "Kaleido", does: "Eight mirrored wedges around the center.",
             code: "photo.xeerpe { .kaleidoscope(segments: 8) }", chain: XeerpeChain { .kaleidoscope(segments: 8) }),
        Look(name: "Paper", does: "Printed and crumpled: facets, creases, a warm fade and grain.",
             code: "photo.xeerpe(.paper())", chain: .paper()),
        Look(name: "Sketchbook", does: "A pencil drawing on grainy paper with soft corners.",
             code: "photo.xeerpe(.sketchbook())", chain: .sketchbook()),
        Look(name: "Toy camera", does: "Punchy warm colors, split edges, dark corners, grain.",
             code: "photo.xeerpe(.toyCamera())", chain: .toyCamera()),
    ]
    @State private var pick = 1

    var body: some View {
        let look = looks[pick]
        VStack(alignment: .leading, spacing: 18) {
            heading("Photo editor", "Pick a look under the photo. Drag the line on the photo to compare it with the original.")
            HStack(alignment: .top, spacing: 24) {
                Compare(before: photo(height: 330), after: photo(height: 330).xeerpe(look.chain))
                    .frame(width: 600, height: 330).clipShape(tile)
                VStack(alignment: .leading, spacing: 10) {
                    Text(look.name).font(.system(.title2, design: .rounded).bold()).foregroundStyle(.white)
                    Text(look.does).foregroundStyle(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
                    CodeView(look.code)
                }
            }
            HStack(spacing: 10) {
                ForEach(looks.indices, id: \.self) { i in
                    Button { pick = i } label: {
                        VStack(spacing: 6) {
                            photo(height: 64).xeerpe(looks[i].chain)
                                .overlay { tile.strokeBorder(.white, lineWidth: i == pick ? 2 : 0) }
                            Text(looks[i].name).font(.caption).foregroundStyle(.white.opacity(i == pick ? 1 : 0.6))
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// `before` left of a vertical line, `after` right of it. Drag to move the
/// line; it starts in the middle.
@MainActor
struct Compare<Before: View, After: View>: View {
    let before: Before, after: After
    @State private var split = 0.5

    var body: some View {
        GeometryReader { g in
            let x = g.size.width * split
            ZStack(alignment: .topLeading) {
                after
                before.mask(alignment: .leading) { Rectangle().frame(width: x) }
                Rectangle().fill(.white).frame(width: 2).shadow(color: .black.opacity(0.5), radius: 2).offset(x: x - 1)
                Circle().fill(.white).frame(width: 18, height: 18).shadow(color: .black.opacity(0.4), radius: 3)
                    .offset(x: x - 9, y: g.size.height / 2 - 9)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { split = min(max($0.location.x / g.size.width, 0), 1) })
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Before and after")
        .accessibilityValue("\(Int(split * 100)) percent before")
        .accessibilityAdjustableAction { d in split = min(max(split + (d == .increment ? 0.1 : -0.1), 0), 1) }
    }
}

/// The filters, each driven by a signal: hover the photos, or move the
/// pointer across the kaleidoscope to turn it.
@MainActor
struct FilterDemo: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Filters", "Each takes signals like any effect. Hover a photo to see it change.")
            HStack(alignment: .top, spacing: 14) {
                step("photo.xeerpe { .sharpen(.hover(from: 0, to: 2)) }") {
                    photo().xeerpe { .sharpen(.hover(from: 0, to: 2)) }.clipShape(tile)
                }
                step("photo.xeerpe {\n    .sketch()\n    .opacity(.hover(from: 1, to: 0.15))\n}") {
                    ZStack { photo(); photo().xeerpe { .sketch().opacity(.hover(from: 1, to: 0.15)) } }.clipShape(tile)
                }
            }
            HStack(alignment: .top, spacing: 14) {
                step("photo.xeerpe {\n    .kaleidoscope(segments: 8, angle: XeerpeVector.tilt.x.remap(-1...1, to: -90, 90))\n}") {
                    photo().xeerpe { .kaleidoscope(segments: 8, angle: XeerpeVector.tilt.x.remap(-1...1, to: -90, 90)) }.clipShape(tile)
                }
                step("photo.xeerpe {\n    .chromatic(.hover(from: 2, to: 12))\n    .vignette(0.4)\n}") {
                    photo().xeerpe { .chromatic(.hover(from: 2, to: 12)).vignette(0.4) }.clipShape(tile)
                }
            }
        }
    }
}

/// A crumpled photo that smooths out and grows when tapped, and crumples
/// back on the next tap.
@MainActor
struct UnfoldPhoto: View {
    @State private var crumpled = snapshotProgress ?? 1.0

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Unfold", "Tap the photo: the crumpled print smooths out as it grows; tap again to crumple it.")
            HStack(alignment: .top, spacing: 28) {
                photo(height: 260).frame(width: 420)
                    .xeerpe(animating: crumpled) { c in
                        .paper(crumple: c)
                        .scale(1 - 0.35 * c)
                    }
                    .rotationEffect(.degrees(-6 * crumpled))
                    .onTapGesture { withAnimation(.spring(duration: 1.1, bounce: 0.25)) { crumpled = crumpled > 0.5 ? 0 : 1 } }
                CodeView("""
                photo.xeerpe(animating: crumpled) { c in
                    .paper(crumple: c)
                    .scale(1 - 0.35 * c)
                }
                withAnimation(.spring(duration: 1.1)) { crumpled = 0 }
                """)
            }
        }
    }
}

@MainActor
private func hudLabel(_ text: String, _ color: Color) -> some View {
    HStack(spacing: 5) {
        Circle().fill(color).frame(width: 7, height: 7)
        Text(text).font(.system(.caption2, design: .monospaced).weight(.bold))
    }
    .foregroundStyle(.white.opacity(0.9)).padding(10)
}

@MainActor
struct DeviceScreens: View {
    /// An old desktop window: title bar, an icon and a line of text.
    private func window() -> some View {
        VStack(spacing: 0) {
            HStack {
                Rectangle().fill(.black).frame(width: 10, height: 10)
                Spacer()
                Text("Untitled").font(.system(.caption, design: .monospaced).weight(.bold))
                Spacer()
            }
            .padding(.horizontal, 8).frame(height: 22).background(Color(white: 0.85))
            HStack(spacing: 14) {
                Image(systemName: "photo.artframe").font(.system(size: 50))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Welcome").font(.system(.title3, design: .serif).bold())
                    Text("Dithered in two tones.").font(.caption)
                }
            }
            .foregroundStyle(.black).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(LinearGradient(colors: [.white, Color(white: 0.55)], startPoint: .top, endPoint: .bottom))
        }
        .frame(height: 170).clipShape(tile)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Screens", "The same photo through a scope, a heat camera and a terminal; a window in 1-bit. The labels sit outside the chain, so they stay sharp. These four looks are showcase recipes written with the public API: copy them into your app.")
            HStack(alignment: .top, spacing: 14) {
                step("photo.xeerpe(.nightVision())") {
                    photo().xeerpe(.nightVision()).clipShape(tile).overlay(alignment: .topLeading) { hudLabel("REC  CAM 02", .red) }
                }
                step("photo.xeerpe(.thermal())") {
                    photo().xeerpe(.thermal()).clipShape(tile).overlay(alignment: .topTrailing) { hudLabel("38.4 °C", .orange) }
                }
                step("photo.xeerpe(.terminal())") { photo().xeerpe(.terminal()) }
            }
            HStack(alignment: .top, spacing: 14) {
                step("window.xeerpe(.oneBit())") { window().xeerpe(.oneBit()) }
                step("photo.xeerpe { .ascii(cell: 7, colored: true) }") { photo().xeerpe { .ascii(cell: 7, colored: true) } }
                step("photo.xeerpe(.oneBit(pixel: 3)\n    .adding { .scanlines(spacing: 3, intensity: 0.2) })") {
                    photo().xeerpe(.oneBit(pixel: 3).adding { .scanlines(spacing: 3, intensity: 0.2) })
                }
            }
        }
    }
}
#endif
