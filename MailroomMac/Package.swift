// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MailroomMac",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Mailroom", targets: ["Mailroom"])
    ],
    targets: [
        .target(name: "MailroomCore", linkerSettings: [.linkedLibrary("sqlite3")]),
        // Fonts are copied into the app by package-mailroom.sh and registered at launch, not compiled.
        .executableTarget(name: "Mailroom", dependencies: ["MailroomCore"], exclude: ["Fonts"]),
        .testTarget(name: "MailroomCoreTests", dependencies: ["MailroomCore"])
    ]
)
