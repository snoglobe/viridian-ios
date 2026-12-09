// The few lines that make ViridianKit an app on an iPhone. Everything else is in the package,
// where it is also built for the Mac, tested and drawn.
import SwiftUI
import ViridianKit

@main
struct ViridianApp: App {
    @State private var app = AppModel()

    var body: some Scene {
        WindowGroup {
            Root(app: app)
        }
    }
}
