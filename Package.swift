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
                // import would conflict with the internal imports of the framework.
                .enableUpcomingFeature("InternalImportsByDefault"),
            ]
        ),
    ]
)
