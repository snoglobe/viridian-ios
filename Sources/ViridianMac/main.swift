// The app on a Mac, for a machine that has no Xcode and no iPhone to run it on.
//
//   swift run ViridianMac --snapshot DIR    draw the app with made-up data, at an iPhone Duo's sizes, into PNG
//                                           files in DIR
//   swift run ViridianMac --icon FILE       draw the app's icon, 1024 points square and with nothing see-through
//   swift run ViridianMac --demo            the app in a window, with made-up data and no service
//   swift run ViridianMac                   the app in a window (the real service, signed in as on a phone)
//
// The drawings are the app's own screens, in windows that are never shown and drawn from there: its split
// view, its lists, its inspector. What they cannot show is what only an iPhone does: where a Duo puts its
// bars, glass as it looks over what moves under it, the keyboard.
import AppKit
import SwiftUI
import ViridianKit

/// A window that stays where it is put: off every screen, where nobody sees it.
final class Unseen: NSWindow {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Draw a view as a window of this size would show it, into a PNG file.
@MainActor
func picture<Shown: View>(_ view: Shown, size: CGSize, dark: Bool, into file: URL) throws {
    let hosting = NSHostingView(rootView: view.environment(\.drawnStill, true))
    // The window says how large the view is, and not the other way round.
    hosting.sizingOptions = []
    let window = Unseen(
        contentRect: CGRect(x: -20_000, y: -20_000, width: size.width, height: size.height),
        styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    window.titlebarAppearsTransparent = true
    window.isReleasedWhenClosed = false
    window.contentView = hosting
    window.setContentSize(size)
    // Ordered in, though off every screen: a window that is not lays out no toolbar.
    window.orderFrontRegardless()
    // What a screen shows settles over a few turns of the run loop: a list fills, a split view lays out.
    for _ in 0..<12 {
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
    }
    let frame = window.contentView?.superview ?? hosting
    guard let bitmap = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) else {
        throw CocoaError(.fileWriteUnknown)
    }
    frame.cacheDisplay(in: frame.bounds, to: bitmap)
    window.orderOut(nil)
    guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
    try png.write(to: file)
    print("drew \(file.lastPathComponent): \(Int(size.width)) by \(Int(size.height)) points")
}

@MainActor
func snapshot(into directory: URL) throws {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    NSApplication.shared.setActivationPolicy(.accessory)
    // An iPhone Duo opened (its inner display), both ways up: the conversations beside the one that is open,
    // and its pane beside that. The display's size in points is as one source has it; nothing in the app
    // goes by it.
    // Upright there is room for two of the three: here the conversation alone, its pane put away.
    let open: [(String, CGSize, Bool)] = [
        ("duo-open-sideways", CGSize(width: 951, height: 669), true),
        ("duo-open-upright", CGSize(width: 669, height: 951), false),
    ]
    // Closed (its outer display), where one thing is shown at a time: the list, and then a conversation,
    // with its pane as a sheet that is not drawn here. A Mac's split view does not fold into one column
    // as an iPhone's does, so the two are drawn each on its own.
    let closed = CGSize(width: 466, height: 678)
    for dark in [false, true] {
        let shade = dark ? "-dark" : ""
        for (name, size, pane) in open {
            // With the conversations folded away: the one that is open, and its pane where there is room.
            try picture(
                Root(app: Demo.app(selecting: "cnv_demo"), showing: .detailOnly, pane: pane), size: size, dark: dark,
                into: directory.appendingPathComponent("\(name)\(shade).png"))
        }
        // All three side by side, as an opened Duo has them sideways. Wider here than a Duo is: a Mac's
        // columns will not go as narrow as an iPhone's, and a window that cannot hold them cannot be drawn.
        try picture(
            Root(app: Demo.app(selecting: "cnv_demo"), showing: .all, pane: true), size: CGSize(width: 1240, height: 669),
            dark: dark, into: directory.appendingPathComponent("three-side-by-side\(shade).png"))
        // In light only: a bare stack's background is not drawn dark from a window that is never shown.
        guard !dark else { continue }
        let app = Demo.app(selecting: "cnv_demo")
        try picture(
            NavigationStack { ConversationsList(app: Demo.app()) }, size: closed, dark: dark,
            into: directory.appendingPathComponent("duo-closed-list.png"))
        try picture(
            ConversationScreen(model: app.model(for: app.conversations[0]))
                .environment(\.horizontalSizeClass, .compact),
            size: closed, dark: dark, into: directory.appendingPathComponent("duo-closed.png"))
        // One agent of the job, as the sheet that a dot of its graph opens: what it changed, and what it did.
        let read = Demo.conversation()
        read.reading = Demo.picked
        for showing in ["diff", "trace"] {
            try picture(
                AgentSheet(model: read, showing: showing), size: closed, dark: dark,
                into: directory.appendingPathComponent("agent-\(showing).png"))
        }
    }
}

/// The app's icon: a machine of the conversation's own (the frame), and in it something said,
/// something answered and something being done.
struct Icon: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.17, green: 0.66, blue: 0.44), Color(red: 0.04, green: 0.29, blue: 0.20)],
                startPoint: .top, endPoint: .bottom)
            RoundedRectangle(cornerRadius: 132, style: .continuous)
                .stroke(.white, lineWidth: 46)
                .frame(width: 620, height: 620)
            VStack(spacing: 62) {
                HStack {
                    Spacer()
                    Capsule().fill(.white).frame(width: 250, height: 70)
                }
                HStack {
                    Capsule().fill(.white.opacity(0.62)).frame(width: 360, height: 70)
                    Spacer()
                }
                HStack(spacing: 30) {
                    Capsule().fill(.white.opacity(0.62)).frame(width: 190, height: 70)
                    Circle().fill(.white).frame(width: 70, height: 70)
                    Spacer()
                }
            }
            .frame(width: 420)
        }
        .frame(width: 1024, height: 1024)
    }
}

/// An app's icon may have nothing see-through in it, not even a channel that says so.
@MainActor
func icon(into file: URL) throws {
    let renderer = ImageRenderer(content: Icon())
    renderer.scale = 1
    let side = 1024
    guard let drawn = renderer.cgImage,
          let context = CGContext(
              data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else {
        throw CocoaError(.fileWriteUnknown)
    }
    context.draw(drawn, in: CGRect(x: 0, y: 0, width: side, height: side))
    let data = NSMutableData()
    guard let flat = context.makeImage(),
          let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil)
    else {
        throw CocoaError(.fileWriteUnknown)
    }
    CGImageDestinationAddImage(destination, flat, nil)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    try (data as Data).write(to: file)
    print("drew \(file.lastPathComponent): \(flat.width) by \(flat.height), see-through: \(flat.alphaInfo != .noneSkipLast && flat.alphaInfo != .none)")
}

struct MacApp: App {
    @State private var app = CommandLine.arguments.contains("--demo") ? Demo.app() : AppModel()
    /// Whether the pane is shown beside the conversation: the same word the window itself keeps.
    @AppStorage("pane.shown") private var pane = true

    /// The conversation that is open, if it is one that can still be closed.
    private var open: Conversation? {
        app.conversations.first { $0.id == app.opened && $0.isOpen }
    }

    var body: some Scene {
        WindowGroup("Viridian") {
            Root(app: app)
                .frame(minWidth: 760, idealWidth: 1180, minHeight: 520, idealHeight: 760)
        }
        // What an iPhone keeps in its bars' overflow is in a Mac's menus, each with its keys.
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Conversation") { app.beginAndOpen() }
                    .keyboardShortcut("n")
                    .disabled(!app.isSignedIn)
                Button("Close Conversation") {
                    if let open { Task { await app.close(open) } }
                }
                .keyboardShortcut("w", modifiers: [.command, .shift])
                .disabled(open == nil)
            }
            CommandGroup(after: .sidebar) {
                Button(pane ? "Hide Progress" : "Show Progress") { pane.toggle() }
                    .keyboardShortcut("0", modifiers: [.command, .option])
            }
            CommandGroup(after: .appSettings) {
                Button("Sign Out") { app.signOut() }
                    .disabled(!app.isSignedIn)
            }
        }
    }
}

let arguments = CommandLine.arguments
if let at = arguments.firstIndex(of: "--snapshot"), arguments.count > at + 1 {
    try MainActor.assumeIsolated {
        try snapshot(into: URL(fileURLWithPath: arguments[at + 1]))
    }
} else if let at = arguments.firstIndex(of: "--icon"), arguments.count > at + 1 {
    try MainActor.assumeIsolated {
        try icon(into: URL(fileURLWithPath: arguments[at + 1]))
    }
} else {
    MacApp.main()
}
