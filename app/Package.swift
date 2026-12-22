// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Kalo",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Kalo",
            path: "Sources/Kalo",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("EventKit"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UserNotifications"),
            ]
        )
    ]
)
