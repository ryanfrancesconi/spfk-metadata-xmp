// swift-tools-version: 6.2
// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi

import PackageDescription

let package = Package(
    name: "spfk-metadata-xmp",
    defaultLocalization: "en",
    platforms: [.macOS(.v15),],
    products: [
        .library(
            name: "SPFKMetadataXMP",
            targets: ["SPFKMetadataXMP", "SPFKMetadataXMPC",]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/ryanfrancesconi/spfk-base", from: "1.2.2"),
        .package(url: "https://github.com/ryanfrancesconi/spfk-filesystem", from: "1.16.0"),
        .package(url: "https://github.com/ryanfrancesconi/spfk-metadata", from: "3.0.0"),
        .package(url: "https://github.com/ryanfrancesconi/spfk-metadata-image", from: "2.0.0"),
        .package(url: "https://github.com/ryanfrancesconi/spfk-time", from: "1.1.3"),
        .package(url: "https://github.com/ryanfrancesconi/spfk-utils", from: "1.6.1"),
        .package(url: "https://github.com/ryanfrancesconi/spfk-xml", from: "1.0.0"),
        .package(url: "https://github.com/ryanfrancesconi/spfk-testing", from: "1.1.0"),
    ],
    targets: [
        .target(
            name: "SPFKMetadataXMP",
            dependencies: [
                .targetItem(name: "SPFKMetadataXMPC", condition: nil),
                .product(name: "SPFKBase", package: "spfk-base"),
                .product(name: "SPFKFileSystem", package: "spfk-filesystem"),
                .product(name: "SPFKMetadata", package: "spfk-metadata"),
                .product(name: "SPFKMetadataImage", package: "spfk-metadata-image"),
                .product(name: "SPFKTime", package: "spfk-time"),
                .product(name: "SPFKUtils", package: "spfk-utils"),
                .product(name: "SPFKXML", package: "spfk-xml"),
            ]
        ),
        .target(
            name: "SPFKMetadataXMPC",
            dependencies: [
                .target(name: "XMPCore"),
                .target(name: "XMPFiles"),
            ],
            publicHeadersPath: "include",
            cSettings: [
                .headerSearchPath("include_private")
            ],
            cxxSettings: [
                .headerSearchPath("include_private"),
                .headerSearchPath("Adobe"),
                .headerSearchPath("Adobe/client-glue"),
                .headerSearchPath("Adobe/XMPCommon"),
                .headerSearchPath("Adobe/XMPCore"),
                .headerSearchPath("Adobe/XMPCommon/Interfaces"),
                .headerSearchPath("Adobe/XMPCommon/Utilities"),
                .headerSearchPath("Adobe/XMPCommon/Interfaces/BaseInterfaces"),
                .headerSearchPath("Adobe/XMPCore/Interfaces"),
            ]
        ),
        .binaryTarget(
            name: "XMPCore",
            path: "Frameworks/XMPCore.xcframework"
        ),
        .binaryTarget(
            name: "XMPFiles",
            path: "Frameworks/XMPFiles.xcframework"
        ),
        .testTarget(
            name: "SPFKMetadataXMPTests",
            dependencies: [
                .targetItem(name: "SPFKMetadataXMP", condition: nil),
                .targetItem(name: "SPFKMetadataXMPC", condition: nil),
                .product(name: "SPFKBase", package: "spfk-base"),
                .product(name: "SPFKTesting", package: "spfk-testing"),
                .product(name: "SPFKBaseTesting", package: "spfk-base"),
                .product(name: "SPFKXML", package: "spfk-xml"),
            ],
            resources: [.process("Resources")],
        ),
    ],
    cxxLanguageStandard: .cxx20
)
