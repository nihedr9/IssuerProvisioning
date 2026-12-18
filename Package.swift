// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "IssuerProvisioning",
    platforms: [.iOS(.v15)],
    products: [
        .library(name: "IssuerProvisioning", targets: ["IssuerProvisioning"]),
    ],
    targets: [
        .target(
            name: "IssuerProvisioning",
            path: "IssuerProvisioning",
            resources: [.process("PrivacyInfo.xcprivacy")],
            swiftSettings: [
                // The package adds a generated file that imports Foundation. Without this setting, its
                // import would conflict with the internal imports of the framework. The Xcode project
                // uses the same setting.
                .enableUpcomingFeature("InternalImportsByDefault"),
            ]
        ),
        .testTarget(
            name: "IssuerProvisioningTests",
            dependencies: ["IssuerProvisioning"],
            path: "IssuerProvisioningTests"
        ),
        // In the Xcode project, this target also isolates its types to the main actor by default. A
        // package needs Swift 6.2 tools for that setting, which would exclude customers on older Xcode.
        .testTarget(
            name: "IssuerProvisioningPublicAPITests",
            dependencies: ["IssuerProvisioning"],
            path: "IssuerProvisioningPublicAPITests"
        ),
    ]
)
