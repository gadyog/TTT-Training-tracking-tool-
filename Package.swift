// swift-tools-version:5.9
import PackageDescription

// Coeur : métier, persistance et import, sans interface (testable partout).
// LearningTrackAI : interface SwiftUI, macOS uniquement.
var targets: [Target] = []
#if os(macOS)
targets.append(.target(name: "Coeur", path: "Sources/Coeur"))
targets.append(.executableTarget(name: "LearningTrackAI", dependencies: ["Coeur"], path: "App"))
#else
targets.append(.systemLibrary(name: "CSQLite", path: "Sources/CSQLite"))
targets.append(.target(name: "Coeur", dependencies: ["CSQLite"], path: "Sources/Coeur"))
#endif
targets.append(.testTarget(name: "CoeurTests", dependencies: ["Coeur"], path: "Tests/CoeurTests"))

let package = Package(name: "LearningTrackAI", platforms: [.macOS(.v14)], targets: targets)
