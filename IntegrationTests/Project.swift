import ProjectDescription

let project = Project(
    name: "IntegrationTests",
    packages: [
        .package(path: "../")
    ],
    targets: [
        .target(
            name: "IntegrationTests",
            destinations: .iOS,
            product: .app,
            bundleId: "com.mparticle.IntegrationTests",
            deploymentTargets: .iOS("15.6"),
            sources: ["Sources/**"],
            dependencies: [
                .package(product: "mParticle-Apple-SDK", type: .runtime),
                .package(product: "mParticle-SwiftUI", type: .runtime)
            ]
        )
    ],
    additionalFiles: [
        .glob(pattern: "wiremock-recordings/**/*.json"),
        .glob(pattern: "*.sh")
    ]
)
