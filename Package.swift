// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "ZapTicket",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "ZapTicket", targets: ["ZapTicket"]),
    ],
    targets: [
        .target(name: "ZapTicketCore"),
        .executableTarget(
            name: "ZapTicket",
            dependencies: ["ZapTicketCore"]
        ),
        .testTarget(name: "ZapTicketCoreTests", dependencies: ["ZapTicketCore"]),
    ],
    swiftLanguageModes: [.v5]
)
