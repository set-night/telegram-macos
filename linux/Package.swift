// swift-tools-version:5.9
import PackageDescription
let package = Package(name: "DocumentMessagesProof", targets: [
    .target(name: "DocumentRecords"),
    .target(name: "DocumentMessages", dependencies: ["DocumentRecords"]),
    .testTarget(name: "DocumentMessagesTests", dependencies: ["DocumentMessages", "DocumentRecords"]),
])
