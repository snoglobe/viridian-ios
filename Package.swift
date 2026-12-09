// swift-tools-version: 6.2
// The app, as a package: everything but the few lines that make it an app on an iPhone is in
// ViridianKit, which also builds for the Mac, so that it can be compiled, tested and looked at
// on a machine that has no Xcode. The iPhone app itself is `App/`, built from `project.yml`.
import PackageDescription

let package = Package(
    name: "Viridian",
    // The design is the one iOS 26 began: glass for what floats, the system's fills for what is read.
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "ViridianKit", targets: ["ViridianKit"]),
    ],
    targets: [
        .target(name: "ViridianKit"),
        .executableTarget(name: "ViridianMac", dependencies: ["ViridianKit"]),
        .testTarget(name: "ViridianKitTests", dependencies: ["ViridianKit"]),
    ]
)
