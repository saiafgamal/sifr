// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Sifr",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Sifr", targets: ["Sifr"]),
        .executable(name: "SifrNativeHost", targets: ["SifrNativeHost"])
    ],
    dependencies: [
        .package(
            url: "https://github.com/neolee/swift-readability.git",
            revision: "53be6c0d9c3723a7f9acb17324d435740347a872"
        ),
        .package(url: "https://github.com/scinfu/SwiftSoup.git", from: "2.13.7")
    ],
    targets: [
        .executableTarget(
            name: "Sifr",
            dependencies: [
                .product(name: "Readability", package: "swift-readability"),
                .product(name: "SwiftSoup", package: "SwiftSoup")
            ],
            path: "Sources/Sifr"
        ),
        .executableTarget(
            name: "SifrNativeHost",
            path: "Sources/SifrNativeHost"
        ),
        .testTarget(
            name: "SifrTests",
            dependencies: ["Sifr"],
            path: "Tests/SifrTests"
        )
    ]
)
