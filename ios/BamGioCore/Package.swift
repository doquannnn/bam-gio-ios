// swift-tools-version: 6.0
import PackageDescription

// Logic thuần của buổi tập: đếm giờ, dựng lịch, định dạng.
// KHÔNG phụ thuộc UIKit/SwiftUI — nhờ vậy `swift test` chạy được trên máy
// không cài Xcode, chỉ cần Command Line Tools.
let package = Package(
    name: "BamGioCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "BamGioCore", targets: ["BamGioCore"]),
    ],
    targets: [
        .target(name: "BamGioCore"),
        .testTarget(name: "BamGioCoreTests", dependencies: ["BamGioCore"]),
    ]
)
