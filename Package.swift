// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Scrollkeeper",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "ScrollkeeperKit", targets: ["ScrollkeeperKit"]),
        .library(name: "ScrollkeeperUI", targets: ["ScrollkeeperUI"]),
        .executable(name: "Scrollkeeper", targets: ["Scrollkeeper"])
    ],
    dependencies: [
        .package(url: "https://github.com/weichsel/ZIPFoundation.git", from: "0.9.19"),
        .package(url: "https://github.com/scooper4711/tabletop-kit.git", from: "1.63.0")
    ],
    targets: [
        // Files on disk: downloads and what happens to old ones, covers, archives, and whose list is there. It knows
        // nothing about the library.
        .target(name: "ScrollkeeperFiles", dependencies: [
            .product(name: "ZIPFoundation", package: "ZIPFoundation")
        ]),
        .target(
            name: "ScrollkeeperKit",
            dependencies: [
                "ScrollkeeperFiles",
                .product(name: "ZIPFoundation", package: "ZIPFoundation"),
                .product(name: "TablesideShared", package: "tabletop-kit"),
                .product(name: "TablesideAccounts", package: "tabletop-kit")
            ],
            // The demo library's PDFs (`make demo-pdfs`).
            resources: [.copy("Demo/Files")]
        ),
        .target(name: "ScrollkeeperUI", dependencies: [
            "ScrollkeeperFiles", "ScrollkeeperKit", .product(name: "TablesideShared", package: "tabletop-kit"),
            .product(name: "TablesideAccounts", package: "tabletop-kit"),
            .product(name: "AppNotices", package: "tabletop-kit")
        ]),
        .executableTarget(name: "Scrollkeeper", dependencies: ["ScrollkeeperUI"]),
        .testTarget(
            name: "ScrollkeeperKitTests",
            dependencies: [
                "ScrollkeeperFiles", "ScrollkeeperKit", "ScrollkeeperUI",
                .product(name: "TablesideShared", package: "tabletop-kit"),
                .product(name: "TablesideAccounts", package: "tabletop-kit"),
                .product(name: "AppNotices", package: "tabletop-kit"),
                // To build archives Finder's `ditto` can't, such as one with an entry outside its folder.
                .product(name: "ZIPFoundation", package: "ZIPFoundation")
            ]
        )
    ]
)
