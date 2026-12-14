// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import AppKit
import Foundation

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private var viewModel: AppViewModel?
    private var statusBarController: StatusBarController?
    private var settingsWindowController: SettingsWindowController?
    private var isShuttingDown = false

    public func applicationDidFinishLaunching(_ notification: Notification) {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else {
            return
        }

        NSApp.setActivationPolicy(.accessory)

        let vm = AppViewModel()
        let settingsController = SettingsWindowController(viewModel: vm)
        let statusController = StatusBarController(
            viewModel: vm,
            onOpenSettings: { [weak settingsController] tab in
                settingsController?.open(tab: tab)
            },
            onQuit: {
                NSApp.terminate(nil)
            }
        )

        vm.onMenuBarNeedsRefresh = { [weak statusController] in
            statusController?.refreshStatusItem()
        }

        self.viewModel = vm
        self.settingsWindowController = settingsController
        self.statusBarController = statusController

        Task {
            await vm.start()
        }
    }

    public func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let vm = viewModel, !isShuttingDown else {
            return .terminateNow
        }
        isShuttingDown = true
        Task {
            await vm.shutdown()
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
