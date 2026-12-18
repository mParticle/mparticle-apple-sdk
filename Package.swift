// swift-tools-version:5.5

import PackageDescription

let package = Package(
    name: "mParticle-Apple-SDK",
    platforms: [.iOS(.v15), .tvOS(.v15)],
    products: [
        .library(
            name: "mParticle-Apple-SDK",
            targets: ["mParticle_Apple_SDK"]
        ),
        .library(
            name: "mParticle-SwiftUI",
            targets: ["mParticle_SwiftUI"]
        )
    ],
    dependencies: [
        .package(
            url: "https://github.com/ROKT/rokt-contracts-apple.git",
            .upToNextMajor(from: "2.1.0")
        )
    ],
    targets: [
        // Swift-only components
        .target(
            name: "mParticle_Apple_SDK_Swift",
            path: "mParticle-Apple-SDK-Swift/Sources",
            linkerSettings: [
                .linkedFramework("SystemConfiguration"),
                .linkedLibrary("sqlite3")
            ]
        ),
        // Objective-C SDK - source-based distribution (internal module: mParticle_Apple_SDK_ObjC)
        .target(
            name: "mParticle_Apple_SDK_ObjC",
            dependencies: [
                "mParticle_Apple_SDK_Swift",
                .product(name: "RoktContracts", package: "rokt-contracts-apple")
            ],
            path: "mParticle-Apple-SDK",
            sources: nil,
            resources: [
                .process("../PrivacyInfo.xcprivacy")
            ],
            publicHeadersPath: "Include",
            cSettings: [
                .headerSearchPath("."),
                .headerSearchPath("Include"),
                .headerSearchPath("Logger"),
                .headerSearchPath("Network"),
                .headerSearchPath("Identity"),
                .headerSearchPath("Event"),
                .headerSearchPath("Ecommerce"),
                .headerSearchPath("Kits"),
                .headerSearchPath("Utils"),
                .headerSearchPath("Persistence"),
                .headerSearchPath("Consent"),
                .headerSearchPath("Data Model")
            ],
            linkerSettings: [
                .linkedFramework("Foundation"),
                .linkedFramework("UIKit", .when(platforms: [.iOS])),
                .linkedFramework("WebKit", .when(platforms: [.iOS])),
                .linkedFramework("UserNotifications", .when(platforms: [.iOS]))
            ]
        ),
        .target(
            name: "mParticle_Apple_SDK",
            dependencies: [
                "mParticle_Apple_SDK_ObjC",
                .product(name: "RoktContracts", package: "rokt-contracts-apple")
            ],
            path: "MParticle/Sources"
        ),
        .target(
            name: "mParticle_SwiftUI",
            dependencies: ["mParticle_Apple_SDK"],
            path: "mParticle-SwiftUI/Sources",
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("UIKit")
            ]
        ),
        .testTarget(
            name: "mParticle_SwiftUITests",
            dependencies: [
                "mParticle_SwiftUI",
                "mParticle_Apple_SDK"
            ],
            path: "mParticle-SwiftUI/Tests"
        )
    ]
)
