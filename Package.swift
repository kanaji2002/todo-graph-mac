// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "TodoGraph",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "TodoGraph",
            path: "Sources/TodoGraph"
        )
    ]
)
