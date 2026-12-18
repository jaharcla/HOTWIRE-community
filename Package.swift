// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HOTWIRENow",
    platforms: [.iOS(.v17)],
    products: [.library(name: "HOTWIRENow", targets: ["HOTWIRENow"])],
    targets: [
        .target(name: "HOTWIRENow", path: ".", exclude: ["Package.swift", "Assets.xcassets", "HotWireTests.swift", "MockBackend.swift", "Info.plist", "xtool.yml", "xtool"], resources: [.copy("Icons")]),
        .testTarget(name: "HOTWIRENowTests", dependencies: ["HOTWIRENow"], path: ".", sources: ["HotWireTests.swift", "MockBackend.swift"])
    ]
)
