<p align="center"><img src="Site/public/logos/xeerpe-swift.png" alt="xeerpe" width="128" height="128"></p>

# xeerpe

Chainable visual effects for SwiftUI, drawn with Metal shaders. Effects take
signals (time, pointer, tilt, a binding, the progress of an async job), so
they move only when something they read changes.

<p align="center"><img src="assets/gif/xeerpe-demo.gif" alt="A voice recorder, a card pack torn open and a thinking orb, drawn with xeerpe" width="640"></p>

xeerpe started as a TypeScript library for CSS backgrounds by
[Nicola Centonze](https://github.com/nicolacentonze): see
[xeerpe](https://github.com/nicolacentonze/xeerpe) and
[xeerpe.io](https://xeerpe.io). This package brings it to SwiftUI.

## Requirements

- Xcode 26 (Swift 6.2) or newer
- iOS 17, macOS 14, tvOS 17, watchOS 10, visionOS 26

## Install

```swift
.package(url: "https://github.com/lupodevelop/swift-xeerpe.git", from: "0.3.0")
```

and add `"xeerpe"` to your target's dependencies.

## Use

A chain is a list of effects applied to a view:

```swift
import xeerpe

card.xeerpe {
    .preset(.midnight, reacting: .tilt)
    .scale(.press(from: 1, to: 0.96))
    .feedback(.impact, sound: .pop, on: .press)
}

photo.xeerpe(.film())
photo.xeerpe(.film().without(.lightLeak))
```

Any value can be a signal:

```swift
bar.xeerpe { .glow(.orange, radius: .binding($volume).mapped(to: 0, 14)) }
```

Effects follow the system's Reduce Motion setting: tilt reads zero and moving
effects hold still.

The scenes in the demo above, in short:

```swift
// Voice recorder: a live waveform and a glowing edge.
wave.xeerpe(.voiceWave(level: .binding($level)))
bar.xeerpe(.edgeGlow(width: 4, in: Capsule()))

// Card pack: the wrapper breaks into falling tiles; the cards catch the light.
pack.xeerpe(animating: torn) { .holoLines().shatter(progress: $0, distance: 160) }
card.xeerpe { .holoLines(spacing: 5).glare(in: shape).tilt3D(angle: 9) }

// Thinking orb: a sphere of dots that ripples, drapes or fills.
Color.clear.xeerpe { .dotSphere(.red, ripple: thinking, drape: building).glow(.orange) }
```

`xeerpe(animating:)` follows `withAnimation`, so a progress value set in an
animation plays frame by frame.

Your own Metal shader becomes an effect that chains like the built-in ones:

```swift
extension XeerpeEffect {
    static func scan(_ progress: XeerpeValue) -> XeerpeEffect {
        .shader("scan", claims: ["scan"], inputs: progress.inputs) { ctx in
            let p = progress.value(in: ctx)
            return .color(ShaderLibrary.bundle(.module).scan(.boundingRect, .float(p)), enabled: p > 0)
        }
    }
}
```

## Showcase

A macOS app with every effect in context, each with the code that makes
it. Build shows how chains work and has a mixer to stack and cross effects;
In apps groups them by use (payments, messaging, status, photo and more);
Reference lists every preset:

```sh
swift run xeerpe-preview
```

`Tools/demo-gifs/render.sh` renders the demo above offscreen, frame by frame,
as GIFs and an MP4 (needs ffmpeg).

## License

MIT. See [LICENSE](LICENSE).
