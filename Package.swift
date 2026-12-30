// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "MealPlanner",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "MealPlannerCore", targets: ["MealPlannerCore"]),
        .executable(name: "MealPlanner", targets: ["MealPlannerApp"]),
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.0.0"),
    ],
    targets: [
        .target(
            name: "MealPlannerCore",
            dependencies: [
                .product(name: "GRDB", package: "GRDB.swift"),
            ]
        ),
        .executableTarget(
            name: "MealPlannerApp",
            dependencies: ["MealPlannerCore"],
            path: "Sources/MealPlannerApp"
        ),
        .testTarget(
            name: "MealPlannerCoreTests",
            dependencies: ["MealPlannerCore"]
        ),
    ]
)
