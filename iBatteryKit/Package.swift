// swift-tools-version: 5.10
// SPDX-License-Identifier: GPL-3.0-only
//
// iBatteryKit contains all hardware-independent logic of iBattery:
// models, the charge policy engine, Boost, weekly scheduling, persistence
// and the gate-based charge limit enforcement algorithm.
//
// It deliberately depends only on Foundation so that it can be built and
// tested on any platform (including Linux CI) without a physical MacBook.

import PackageDescription

let package = Package(
    name: "iBatteryKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "iBatteryCore", targets: ["iBatteryCore"]),
    ],
    targets: [
        .target(name: "iBatteryCore"),
        .testTarget(name: "iBatteryCoreTests", dependencies: ["iBatteryCore"]),
    ]
)
