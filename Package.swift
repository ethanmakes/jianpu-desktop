// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Jianpu",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Jianpu", targets: ["Jianpu"])
    ],
    targets: [
        .target(
            name: "JianpuCore",
            path: "Sources/JianpuCore",
            resources: [
                .copy("Resources/Data")
            ]
        ),
        .executableTarget(
            name: "Jianpu",
            dependencies: ["JianpuCore"],
            path: "Sources/Jianpu",
            linkerSettings: [
                .linkedFramework("Carbon")
            ]
        ),
        .testTarget(
            name: "JianpuTests",
            dependencies: ["JianpuCore"],
            path: "Tests/JianpuTests"
        )
    ]
)
