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
        .package(url: "https://github.com/AtelierScala/GRDB.swift.git", from: "7.0.0"),
        .package(url: "https://github.com/tid-kijyun/Kanna.git", from: "5.0.0"),
        .package(url: "https://github.com/zurschneider/ZIPFoundation.git", from: "0.9.0"),
    ],
    targets: [
        .target(
            name: "MealPlannerCore",
            dependencies: [
                .product(name: "GRDB", package: "GRDB.swift"),
                .product(name: "Kanna", package: "Kanna"),
                .product(name: "ZIPFoundation", package: "ZIPFoundation"),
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
