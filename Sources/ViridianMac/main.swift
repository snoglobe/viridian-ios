// The app on a Mac, for a machine that has no Xcode and no iPhone to run it on.
//
//   swift run ViridianMac --snapshot DIR    draw the screens with made-up data, at an iPhone Duo's two sizes,
//                                           into PNG files in DIR
//   swift run ViridianMac --icon FILE       draw the app's icon, 1024 points square and with nothing see-through
//   swift run ViridianMac                   the app in a window (the real service, signed in as on a phone)
//
// The drawings are of what is said and done and of the pane, as the app lays them out. What only a
// running app has (scrolling, the keyboard, a sheet) is not in them.
import AppKit
import SwiftUI
import ViridianKit

/// The conversation's screen as it stands still: what a narrow or a wide screen shows, without what scrolls.
struct Still: View {
    let model: ConversationModel
    let size: CGSize

    var body: some View {
        Group {
            if Width.isWide(size.width) {
                HStack(spacing: 0) {
                    column { TranscriptRows(transcript: model.transcript) }
                        .frame(width: size.width * 0.56)
                    Divider()
                    VStack(alignment: .leading) {
                        PaneRows(model: model)
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                }
            } else {
                column { TranscriptRows(transcript: model.transcript) }
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func column<Rows: View>(@ViewBuilder _ rows: () -> Rows) -> some View {
        VStack(spacing: 0) {
            Text(model.title).font(.headline).padding(.vertical, 10)
            Divider()
            VStack { rows() }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            Spacer(minLength: 0)
            if !Width.isWide(size.width) {
                PaneStrip(model: model) {}
            }
            HStack {
                Text("Say something").foregroundStyle(.secondary)
                Spacer()
                Image(systemName: "stop.circle.fill").font(.system(size: 28)).foregroundStyle(.red)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.bar)
        }
    }
}

@MainActor
func snapshot(into directory: URL) throws {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let model = Demo.conversation()
    // An iPhone Duo: folded (its outer screen), and opened (its inner one) both ways up. The inner
    // screen's size in points is as one source has it, and is to be checked in a simulator.
    let screens: [(String, CGSize)] = [
        ("duo-folded", CGSize(width: 466, height: 678)),
        ("duo-open-upright", CGSize(width: 669, height: 951)),
        ("duo-open-sideways", CGSize(width: 951, height: 669)),
    ]
    for (name, size) in screens {
        for dark in [false, true] {
            let still = Still(model: model, size: size)
                .environment(\.colorScheme, dark ? .dark : .light)
            let renderer = ImageRenderer(content: still)
            renderer.scale = 2
            guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
                  let bitmap = NSBitmapImageRep(data: tiff), let png = bitmap.representation(using: .png, properties: [:])
            else {
                print("could not draw \(name)")
                continue
            }
            let file = directory.appendingPathComponent("\(name)\(dark ? "-dark" : "").png")
            try png.write(to: file)
            print("drew \(file.lastPathComponent): \(Int(size.width)) by \(Int(size.height)) points")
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
    @State private var app = AppModel()

    var body: some Scene {
        WindowGroup("Viridian") {
            Root(app: app)
                .frame(minWidth: 466, idealWidth: 951, minHeight: 600, idealHeight: 669)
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
