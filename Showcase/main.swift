// The showcase window. With a path argument it writes a PNG of a tab
// instead (second argument: a tab such as reveal; third: a catalog
// category). Pointer and tap effects need the live window. macOS only.
#if os(macOS)
import SwiftUI
import AppKit
import xeerpe

/// Set only when writing a PNG: the grid of every preset is too tall to render as one image.
nonisolated(unsafe) var snapshotLimit: Int?
nonisolated(unsafe) var snapshotCategory: XeerpeCategory?
/// Set only when writing a PNG, from XEERPE_PROGRESS: freezes progress-driven demos at that value.
nonisolated(unsafe) var snapshotProgress: Double? = ProcessInfo.processInfo.environment["XEERPE_PROGRESS"].flatMap(Double.init)

/// One tab as a page: its name and what it holds, then its sections, each
/// with an id the sidebar can scroll to.
@MainActor
struct Sheet: View {
    let tab: Tab
    let start: Double
    var body: some View {
        VStack(alignment: .leading, spacing: 44) {
            VStack(alignment: .leading, spacing: 6) {
                Text("xeerpe · \(tab.group)").font(.system(.callout, design: .rounded).weight(.semibold)).foregroundStyle(.white.opacity(0.4))
                Text(tab.rawValue).font(.system(size: 40, weight: .bold, design: .rounded)).foregroundStyle(.white)
                Text(tab.blurb).foregroundStyle(.white.opacity(0.6))
            }
            ForEach(tab.sections(start: start)) { section in
                section.view.id(section.id)
            }
        }
        .padding(36)
        .frame(width: 1000, alignment: .leading)
        .background(ink)
        .environment(\.colorScheme, .dark)
    }
}

/// The live window: the tabs in a sidebar, grouped, with the open tab's
/// sections under it; the selected tab scrolls beside it and a section
/// name scrolls to that section.
@MainActor
struct ShowcaseWindow: View {
    @State var tab: Tab
    @State private var jump: String?

    var body: some View {
        HStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Tab.allCases) { t in
                        // A group's name above its first tab.
                        if Tab.allCases.first(where: { $0.group == t.group }) == t {
                            Text(t.group.uppercased()).font(.caption2.weight(.semibold)).foregroundStyle(.white.opacity(0.35))
                                .padding(.horizontal, 12).padding(.top, t == Tab.allCases.first ? 0 : 14).padding(.bottom, 4)
                        }
                        Button { tab = t } label: {
                            Label(t.rawValue, systemImage: t.symbol).frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(t == tab ? .white.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 8))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(t == tab ? .white : .white.opacity(0.6))
                        if t == tab {
                            ForEach(t.sections(start: 0)) { section in
                                Button { jump = section.id } label: {
                                    Text(section.title).font(.callout).frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.leading, 40).padding(.vertical, 4)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(.white.opacity(0.5))
                            }
                            .padding(.bottom, 6)
                        }
                    }
                }
                .padding(.top, 52).padding(.horizontal, 10).padding(.bottom, 20)
            }
            .frame(width: 210)
            .background(Color(red: 0.06, green: 0.065, blue: 0.095))
            ScrollViewReader { proxy in
                ScrollView { Sheet(tab: tab, start: 0) }
                    .id(tab)
                    .defaultScrollAnchor(.top)
                    .onChange(of: jump) { _, target in
                        guard let target else { return }
                        withAnimation(.easeInOut(duration: 0.45)) { proxy.scrollTo(target, anchor: .top) }
                        jump = nil
                    }
            }
        }
        .background(ink)
        .environment(\.colorScheme, .dark)
    }
}

let args = Array(CommandLine.arguments.dropFirst())
if let scene = ProcessInfo.processInfo.environment["XEERPE_FRAMES"], let dir = args.first {
    try renderFrames(scene, into: URL(fileURLWithPath: dir))
} else if let out = args.first {
    let tab = Tab.allCases.first { $0.rawValue.lowercased() == args.dropFirst().first } ?? .catalog
    snapshotLimit = 12
    snapshotCategory = args.dropFirst(2).first.flatMap { XeerpeCategory(rawValue: $0) }
    let renderer = ImageRenderer(content: Sheet(tab: tab, start: 0.55))
    renderer.scale = 2
    for _ in 0..<6 { _ = renderer.cgImage; RunLoop.current.run(until: Date().addingTimeInterval(0.05)) }
    if let image = renderer.nsImage, let tiff = image.tiffRepresentation,
       let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
        try png.write(to: URL(fileURLWithPath: out))
        print("wrote \(out)")
    } else {
        print("render failed"); exit(1)
    }
} else {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 1220, height: 900),
        styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
        backing: .buffered, defer: false)
    window.title = "xeerpe"
    window.titlebarAppearsTransparent = true
    window.appearance = NSAppearance(named: .darkAqua)
    window.backgroundColor = NSColor(red: 0.04, green: 0.045, blue: 0.07, alpha: 1)
    window.contentView = NSHostingView(rootView: ShowcaseWindow(tab: Tab.allCases.first { $0.rawValue.lowercased() == ProcessInfo.processInfo.environment["XEERPE_TAB"] } ?? .start))
    window.center()
    window.makeKeyAndOrderFront(nil)
    app.activate(ignoringOtherApps: true)
    app.run()
}
#else
print("xeerpe-preview runs on macOS only")
#endif
