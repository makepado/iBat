// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import AppKit
import Observation
import SwiftUI
import iBatteryCore

/// Manages the native macOS Settings window and releases its content when closed.
@MainActor
public final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let viewModel: AppViewModel
    private let tabModel = SelectedTabModel()
    private var window: NSWindow?

    public init(viewModel: AppViewModel) {
        self.viewModel = viewModel
        super.init()
    }

    public func open(tab: SettingsTab = .general) {
        tabModel.selectedTab = tab

        if let window {
            updateTitle(for: window)
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }

        let host = SettingsWindowHost(viewModel: viewModel, tabModel: tabModel) { [weak self] in
            if let window = self?.window {
                self?.updateTitle(for: window)
            }
        }
        let hostingController = NSHostingController(rootView: host)
        let newWindow = NSWindow(contentViewController: hostingController)
        newWindow.styleMask = [.titled, .closable, .miniaturizable]
        newWindow.setContentSize(NSSize(width: 560, height: 440))
        newWindow.center()
        newWindow.isReleasedWhenClosed = false
        newWindow.delegate = self
        updateTitle(for: newWindow)

        self.window = newWindow
        NSApp.activate(ignoringOtherApps: true)
        newWindow.makeKeyAndOrderFront(nil)
    }

    public func windowWillClose(_ notification: Notification) {
        window?.contentViewController = nil
        window = nil
    }

    private func updateTitle(for window: NSWindow) {
        window.title = L10n.settingsWindowTitle(viewModel.localization)
    }
}

@MainActor
@Observable
private final class SelectedTabModel {
    var selectedTab: SettingsTab = .general
}

private struct SettingsWindowHost: View {
    let viewModel: AppViewModel
    @Bindable var tabModel: SelectedTabModel
    let onLanguageUpdated: () -> Void

    var body: some View {
        SettingsView(viewModel: viewModel, selectedTab: $tabModel.selectedTab)
            .onChange(of: viewModel.localization.language) { _, _ in
                onLanguageUpdated()
            }
    }
}
