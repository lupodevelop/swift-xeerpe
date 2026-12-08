#if os(macOS)
import SwiftUI
import xeerpe

// Tabs come in three groups: how chains are built and mixed, where an app
// would use the effects, and the reference tabs. Each tab is a list of named
// sections: the page shows them in order, the sidebar lists them and jumps
// to them.

enum Tab: String, CaseIterable, Identifiable {
    case start = "Start", mix = "Mix", interact = "Interact", payments = "Payments", messaging = "Messaging", privacy = "Privacy", status = "Status", feedback = "Feedback"
    case photo = "Photo", play = "Play", brand = "Brand", reveal = "Reveal", backgrounds = "Backgrounds", catalog = "Catalog"
    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .start: "play.circle"
        case .mix: "square.stack.3d.up"
        case .interact: "cursorarrow.click.2"
        case .payments: "creditcard"
        case .messaging: "bubble.left.and.bubble.right"
        case .privacy: "lock"
        case .status: "gauge.with.dots.needle.50percent"
        case .feedback: "hand.tap"
        case .photo: "camera"
        case .play: "gamecontroller"
        case .brand: "seal"
        case .reveal: "eye"
        case .backgrounds: "drop"
        case .catalog: "square.grid.3x3"
        }
    }

    var group: String {
        switch self {
        case .start, .mix: "Build"
        case .reveal, .backgrounds, .catalog: "Reference"
        default: "In apps"
        }
    }

    /// One line under the tab's title.
    var blurb: String {
        switch self {
        case .start: "How a chain works: effects, signals, animation, and your own shader."
        case .mix: "Chains built by hand: stack effects, take looks apart, cross two looks."
        case .interact: "Real controls to press, drag and open, each answering with effects."
        case .payments: "Wallets, cards, tickets and the moments money moves."
        case .messaging: "Chat, an assistant, voice, and messages that leave in style."
        case .privacy: "Hiding and showing: blur, pixels, a vault."
        case .status: "Loading, jobs, uploads, storage, states of a device."
        case .feedback: "Answers to what the user does: limits, pulses, holds, bursts."
        case .photo: "An editor, filters, film, prints and screens."
        case .play: "Games and collectibles."
        case .brand: "Icons, logos, feature cards, signs and fine finishes."
        case .reveal: "Content uncovered by the pointer, a progress or a wave."
        case .backgrounds: "Surfaces made of layers, still or moving."
        case .catalog: "Every preset, by category."
        }
    }

    /// The tab's sections in page order. Their titles name them in the sidebar.
    @MainActor
    func sections(start: Double) -> [ShowcaseSection] {
        switch self {
        case .start: [
            .init("Basics") { BasicsGrid() },
            .init("Animation") { MotionBasics() },
            .init("CRT") { CRTDemo() },
            .init("Your own shader") { ScannerDemo() },
        ]
        case .mix: [
            .init("Mixer") { MixerSection() },
            .init("Anatomy") { AnatomySection() },
            .init("Hybrids") { HybridsSection() },
        ]
        case .interact: [
            .init("Menu") { FlyingMenu() },
            .init("Buttons") { ButtonShelf() },
            .init("Effort") { EffortSlider() },
            .init("Folders") { FolderCards() },
            .init("Card pack") { CardPack() },
            .init("Recorder") { GlassRecorder() },
            .init("Feature tabs") { FeatureTabs() },
            .init("Streak") { StreakIsland() },
            .init("Agent cards") { AgentCards() },
            .init("Upgrade") { UpgradeModal() },
        ]
        case .payments: [
            .init("Wallet") { phoneSection("Wallet", "The wallet hides the balance behind the eye; rows show under the pointer.") { WalletPhone() } },
            .init("Cards") { CardRow() },
            .init("Metal card") { MetalCardDemo() },
            .init("Plans") { SignsDemo(cards: true) },
            .init("Ticket") { TicketDemo() },
            .init("Send a gift") { SendGift() },
            .init("Tap to Cash") { TapToCash() },
            .init("Lift to pay") { LiftToPay() },
            .init("Sending to sent") { SendingWave() },
            .init("Coupon") { CouponDemo() },
        ]
        case .messaging: [
            .init("Chat") { phoneSection("Chat", "Tap a spoiler to dissolve it, tap again to hide it.") { ChatPhone() } },
            .init("Assistant") { AssistantDemo() },
            .init("Text that rises") {
                if #available(macOS 15, *) { TextRiseDemo() } else { heading("Text that rises", "Needs macOS 15.") }
            },
            .init("Voice") { VoicePanel() },
            .init("Voice prompt") { VoicePrompt() },
            .init("Gooey") { GooeyDemo() },
            .init("Delete with fire") { BurnDemo() },
        ]
        case .privacy: [
            .init("Lock screen") {
                phoneSection("Lock screen", "Notifications stay blurred until the pointer is on them. The clock and the wallpaper turn with the tilt.") { LockPhone() }
            },
            .init("Privacy mode") { PrivacyDemo() },
            .init("Progressive blur") { ProgressiveBlur() },
            .init("Pixel, glitch, rain") { RetroScreens() },
            .init("Vault") { VaultDemo() },
        ]
        case .status: [
            .init("Lazy loading") { LoadingFeed() },
            .init("Jobs") {
                VStack(alignment: .leading, spacing: 18) {
                    heading("Jobs", "Any async work as a job: a model, a fingerprint, a render. Its phase, progress and result are signals every effect can read.")
                    ExportDemo()
                }
            },
            .init("Upload") { UploadPreview() },
            .init("Storage") { StorageScanner() },
            .init("Status orbs") { StatusOrbs() },
            .init("Pairing") { PairingTunnel() },
            .init("Thinking orb") { ThinkingOrb() },
        ]
        case .feedback: [
            .init("Volume limit") { VolumeLimit() },
            .init("Pulse and light") { PulseAndLight() },
            .init("Hold to delete") { HoldToDelete() },
            .init("Smoke and sparks") { SmokeSparksDemo() },
            .init("Genie") { GenieDemo() },
        ]
        case .photo: [
            .init("Photo editor") { PhotoEditor() },
            .init("Filters") { FilterDemo() },
            .init("Film, piece by piece") { FilmDemo() },
            .init("Unfold") { UnfoldPhoto() },
            .init("Screens") { DeviceScreens() },
        ]
        case .play: [
            .init("Scratch ticket") { ScratchTicket() },
            .init("Holo cards") { HoloCards() },
            .init("Game Boy") { GameBoyDemo() },
            .init("Cartoon") { ToonDemo() },
            .init("Anime, manga, comic") { ComicChains() },
            .init("VHS and riso") { TapePrintDemo() },
        ]
        case .brand: [
            .init("App icon") { AppIconDemo() },
            .init("Symbols") { Glyphs() },
            .init("Feature cards") { FeatureCards() },
            .init("Signs") { SignsDemo() },
            .init("Hot foil") { FoilDemo() },
            .init("Engraved dial") { DialDemo() },
            .init("Jewels") { JewelDemo() },
            .init("Holographic card") { FoilCard() },
            .init("Elemental cards") { ElementPills() },
        ]
        case .reveal: [
            .init("Reveals") { Reveals(start: start) },
            .init("Dither waves") { DitherStates() },
            .init("Delete to dust") { DustDelete() },
        ]
        case .backgrounds: [.init("Surfaces") { Surfaces() }, .init("Shader dial") { ShaderDial() }]
        case .catalog: [.init("Presets") { CatalogBrowser() }]
        }
    }
}

/// A part of a tab's page, named for the sidebar.
struct ShowcaseSection: Identifiable {
    let title: String
    let view: AnyView
    var id: String { title }

    @MainActor
    init(_ title: String, @ViewBuilder _ content: () -> some View) {
        self.title = title
        self.view = AnyView(content())
    }
}

#endif
