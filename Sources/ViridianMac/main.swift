// The app on a Mac, for a machine that has no Xcode and no iPhone to run it on.
//
//   swift run ViridianMac --snapshot DIR    draw the screens with made-up data, at an iPhone Duo's two sizes,
//                                           into PNG files in DIR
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
} else {
    MacApp.main()
}
