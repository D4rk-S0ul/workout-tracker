// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "workout-tracker",
    platforms: [
        .iOS(.v17),
    ],
    products: [
        .library(name: "WorkoutCore", targets: ["WorkoutCore"]),
        .library(name: "WorkoutStore", targets: ["WorkoutStore"]),
        .library(name: "WorkoutApp", targets: ["WorkoutApp"]),
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.0.0"),
    ],
    targets: [
        .target(name: "WorkoutCore", dependencies: []),
        .target(
            name: "WorkoutStore",
            dependencies: ["WorkoutCore", .product(name: "GRDB", package: "GRDB.swift")]
        ),
        .target(name: "WorkoutApp", dependencies: ["WorkoutCore", "WorkoutStore"]),
        .testTarget(name: "WorkoutCoreTests", dependencies: ["WorkoutCore"]),
        .testTarget(
            name: "WorkoutStoreTests",
            dependencies: [
                "WorkoutCore", "WorkoutStore",
                .product(name: "GRDB", package: "GRDB.swift"),
            ]
        ),
        .testTarget(
            name: "WorkoutAppTests",
            dependencies: ["WorkoutCore", "WorkoutApp"]
        ),
    ]
)
