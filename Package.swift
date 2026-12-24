// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "HoldPad",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure logic: no AppKit, no hardware. Everything here is covered by HoldPadChecks.
        .target(name: "HoldPadCore"),
        .executableTarget(name: "HoldPad", dependencies: ["HoldPadCore"]),
        // A plain executable, because XCTest does not ship with the Command Line Tools.
        .executableTarget(name: "HoldPadChecks", dependencies: ["HoldPadCore"]),
    ]
)
