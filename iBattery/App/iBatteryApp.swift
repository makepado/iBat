// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import SwiftUI

@main
struct iBatteryApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}
