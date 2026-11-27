// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "NotchTerminal",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "NotchTerminal", targets: ["NotchTerminal"])],
    targets: [
        .target(
            name: "SwiftTerm",
            path: "Vendor/SwiftTerm/Sources/SwiftTerm",
            exclude: ["Documentation.docc", "iOS", "Mac/README.md"],
            resources: [.copy("Apple/Metal/Shaders.metal")]
        ),
        .executableTarget(name: "NotchTerminal", dependencies: ["SwiftTerm"]),
    ]
)
