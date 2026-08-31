// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MailroomMac",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "MailroomMac", targets: ["MailroomMac"])],
    targets: [
        .executableTarget(
            name: "MailroomMac",
            path: "Sources/MailroomMac",
            exclude: [
                "Resources/characters-normalized/manifest.json",
                "Resources/slices/room-kit/manifest.json",
                "Resources/slices/furniture-kit/manifest.json",
                "Resources/slices/mail-states/manifest.json"
            ],
            resources: [.process("Resources")]
        )
    ]
)
