#if os(macOS)
import SwiftUI

/// A section title with one line on what to do with it.
@MainActor
func heading(_ title: String, _ hint: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
        Text(title).font(.system(.title2, design: .rounded).bold()).foregroundStyle(.white)
        Text(hint).foregroundStyle(.white.opacity(0.55))
    }
}

/// One step of an example: the view, and the code that makes it under it.
@MainActor
func step(_ code: String, @ViewBuilder _ view: () -> some View) -> some View {
    VStack(alignment: .leading, spacing: 8) {
        VStack(alignment: .leading, spacing: 8) { view() }
        CodeView(code)
    }
    .frame(maxWidth: .infinity, alignment: .topLeading)
}

/// A smaller title, for a block inside a section.
@MainActor
func caption(_ title: String, _ hint: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
        Text(title).font(.system(.title3, design: .rounded).bold()).foregroundStyle(.white)
        Text(hint).font(.callout).foregroundStyle(.white.opacity(0.55)).fixedSize(horizontal: false, vertical: true)
    }
}

/// A phone mockup beside the title of what it shows.
@MainActor
func phoneSection(_ title: String, _ hint: String, @ViewBuilder _ phone: () -> some View) -> some View {
    HStack(alignment: .top, spacing: 28) {
        phone()
        heading(title, hint).frame(maxWidth: .infinity, alignment: .leading)
    }
}
#endif
