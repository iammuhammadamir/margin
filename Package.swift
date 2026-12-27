// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "FocusNotepad",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/openid/AppAuth-iOS.git", exact: "3.1.0")
    ],
    targets: [
        .target(name: "Notebook"),
        .executableTarget(name: "MacPad", dependencies: [
            "Notebook", .product(name: "AppAuth", package: "AppAuth-iOS")
        ]),
        .testTarget(name: "NotebookTests", dependencies: ["Notebook"])
    ]
)
