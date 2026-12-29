// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "kmap",
    // Apple platforms only.
    platforms: [
        .macOS(.v13)
    ],
    targets: [
        // Deflate and inflate of whole buffers, with the same bytes on every platform. See
        // Sources/CLibdeflate/README.md.
        .target(
            name: "CLibdeflate",
            path: "Sources/CLibdeflate",
            exclude: ["README.md", "COPYING"],
            // Third-party code, so its warnings are off.
            cSettings: [.unsafeFlags(["-w"])]
        ),
        // The image decoder, see Sources/CStbImage/stb_image.c. The formats are those of icons. No
        // stdio: Swift reads the files, as a path may have Cyrillic letters.
        .target(
            name: "CStbImage",
            path: "Sources/CStbImage",
            cSettings: [
                .define("STBI_NO_STDIO"),
                .define("STBI_NO_PSD"),
                .define("STBI_NO_HDR"),
                .define("STBI_NO_PIC"),
                .define("STBI_NO_PNM"),
                .define("STBI_NO_TGA")
                // No STBI_THREAD_LOCAL: stb sets it itself, and a define would conflict.
            ]
        ),
        // NEON and SSE loops. They move bytes within a vector, which Swift's SIMD types cannot.
        .target(
            name: "CVector",
            path: "Sources/CVector"
        ),
        // Test-only: keeps a lost main-queue wake-up from hanging a Linux test run.
        .target(
            name: "CMainQueueNudge",
            path: "Tests/CMainQueueNudge"
        ),
        .executableTarget(
            name: "kmap",
            dependencies: ["CLibdeflate", "CStbImage", "CVector"],
            path: "Sources/kmap",
            linkerSettings: [
                // For the file dialogs, see
                // Sources/kmap/Core/Platform/Dialog/WindowsFileDialog.swift.
                .linkedLibrary("comdlg32", .when(platforms: [.windows])),
                .linkedLibrary("shell32", .when(platforms: [.windows])),
                .linkedLibrary("ole32", .when(platforms: [.windows])),
                .linkedLibrary("user32", .when(platforms: [.windows]))
            ]
        ),
        // Mirrors the source tree.
        .testTarget(
            name: "kmapTests",
            dependencies: ["kmap", "CVector", "CMainQueueNudge"],
            path: "Tests",
            exclude: ["CMainQueueNudge"]
        )
    ]
)
