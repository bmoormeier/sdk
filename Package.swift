// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "MEGASDK",
    platforms: [
        .iOS(.v15),
        .tvOS(.v17),
        .macOS(.v10_15)
    ],
    products: [
        .library(
            name: "MEGASdkCpp",
            targets: ["MEGASdkCpp"]),
        .library(
            name: "MEGASdk",
            targets: ["MEGASdk"])
    ],
    dependencies: [
    ],
    targets: [
        .target(
            name: "MEGASdkCpp",
            dependencies: ["libcryptopp",
                           "libuv",
                           "libcurl",
                           "libsodium",
                           "libopenssl"],
            path: "./",
            exclude: [
                "bindings",
                "cmake",
                "contrib",
                "examples",
                "src/android",
                "src/process.cpp",
                "src/gfx/isolatedprocess.cpp",
                "src/common/client_adapter_with_sync.cpp",
                "src/common/platform/windows",
                "src/file_service/documentation",
                "src/fuse/supported",
                "third_party/utf8proc/utf8proc_data.c",
                "src/win32",
                "tests",
                "tools"
            ],
            cxxSettings: [
                .headerSearchPath("bindings/ios"),
                .headerSearchPath("include/mega/osx"),
                .headerSearchPath("include/mega/posix"),
                .headerSearchPath("src/common/platform/posix"),
                .headerSearchPath("src/file_service"),
                .headerSearchPath("src/fuse/unsupported"),
                .headerSearchPath("third_party"),
                .define("ENABLE_CHAT"),
                .define("HAVE_LIBUV"),
                .define("USE_IOS"),
                .define("USE_OPENSSL"),
                .define("NDEBUG", .when(configuration: .release))
            ],
            linkerSettings: [
                // Frameworks
                .linkedFramework("QuickLookThumbnailing", .when(platforms: [.iOS, .macOS, .macCatalyst])),
                .linkedFramework("CoreFoundation"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("CoreImage"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("Foundation"),
                .linkedFramework("ImageIO"),
                .linkedFramework("Security"),
                .linkedFramework("UIKit", .when(platforms: [.iOS, .tvOS, .macCatalyst])),
                .linkedFramework("UniformTypeIdentifiers"),
                .linkedFramework("SystemConfiguration", .when(platforms: [.macOS])),
                // Libraries
                .linkedLibrary("z"),
                .linkedLibrary("sqlite3"),
                .linkedLibrary("icucore")
            ]
        ),
        .target(
            name: "MEGASdk",
            dependencies: ["MEGASdkCpp"],
            path: "bindings/ios",
            cxxSettings: [
                .headerSearchPath("../../include"),
                .define("ENABLE_CHAT"),
                .define("HAVE_LIBUV"),
                .headerSearchPath("Private")
            ]
        ),
        .binaryTarget(
            name: "libcryptopp",
            path: "bindings/tvos/xcframework/libcryptopp.xcframework"),
        .binaryTarget(
            name: "libcurl",
            path: "bindings/tvos/xcframework/libcurl.xcframework"),
        .binaryTarget(
            name: "libsodium",
            path: "bindings/tvos/xcframework/libsodium.xcframework"),
        .binaryTarget(
            name: "libuv",
            path: "bindings/tvos/xcframework/libuv.xcframework"),
        .binaryTarget(
            name: "libopenssl",
            path: "bindings/tvos/xcframework/libopenssl.xcframework")
    ],
    cxxLanguageStandard: .cxx17
)
