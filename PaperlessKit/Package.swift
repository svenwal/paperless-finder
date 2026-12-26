// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PaperlessKit",
    platforms: [.macOS(.v13)],
    products: [.library(name: "PaperlessKit", targets: ["PaperlessKit"])],
    targets: [
        .target(name: "PaperlessKit"),
        .testTarget(name: "PaperlessKitTests", dependencies: ["PaperlessKit"]),
    ]
)
