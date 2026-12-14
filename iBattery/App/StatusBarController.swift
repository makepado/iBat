// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import AppKit
import SwiftUI
import iBatteryCore

/// Owns the menu bar `NSStatusItem` and lazily-mounted `NSPopover`.
///
/// The SwiftUI popover view hierarchy is created only when opened and torn
/// down immediately on close so zero UI rendering happens in the background.
@MainActor
public final class StatusBarController: NSObject, NSPopoverDelegate {
    private let viewModel: AppViewModel
    private let onOpenSettings: (SettingsTab) -> Void
    private let onQuit: () -> Void

    private let statusItem: NSStatusItem
    private let popover: NSPopover

    public init(
        viewModel: AppViewModel,
        onOpenSettings: @escaping (SettingsTab) -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.onOpenSettings = onOpenSettings
        self.onQuit = onQuit
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.popover = NSPopover()
        super.init()

        popover.behavior = .transient
        popover.animates = true
        popover.contentSize = NSSize(width: 340, height: 450)
        popover.delegate = self

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(togglePopover(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.imagePosition = .imageLeading
        }

        refreshStatusItem()
    }

    public func refreshStatusItem() {
        guard let button = statusItem.button else { return }
        let state = viewModel.state
        let l = viewModel.localization

        let symbolName: String
        let accessibilityText: String
        let titleText: String

        if let battery = state.battery {
            symbolName = symbol(for: battery, boostActive: state.boost.isActive)
            accessibilityText = L10n.accessibilityMenuBarStatus(battery.percentage, l)
            titleText = " " + L10n.percentage(battery.percentage, l)
        } else {
            symbolName = "battery.0"
            accessibilityText = L10n.accessibilityMenuBarUnknown(l)
            titleText = ""
        }

        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: accessibilityText)
        image?.isTemplate = true
        button.image = image
        button.toolTip = accessibilityText
        button.setAccessibilityLabel(accessibilityText)

        let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        button.attributedTitle = NSAttributedString(
            string: titleText,
            attributes: [.font: font]
        )
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        if popover.isShown {
            popover.performClose(sender)
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        guard let button = statusItem.button else { return }
        let rootView = PopoverView(
            viewModel: viewModel,
            onOpenSettings: { [weak self] tab in
                self?.popover.performClose(nil)
                self?.onOpenSettings(tab)
            },
            onQuit: { [weak self] in
                self?.popover.performClose(nil)
                self?.onQuit()
            }
        )
        let hosting = NSHostingController(rootView: rootView)
        hosting.sizingOptions = .preferredContentSize
        popover.contentViewController = hosting
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    public func popoverDidClose(_ notification: Notification) {
        // Release SwiftUI hosting tree while closed to keep idle memory/CPU near zero.
        popover.contentViewController = nil
    }

    private func symbol(for battery: BatteryStatus, boostActive: Bool) -> String {
        if battery.isCharging || (battery.isPluggedIn && boostActive) {
            return "battery.100.bolt"
        }
        switch battery.percentage {
        case 88...100: return "battery.100"
        case 63..<88: return "battery.75"
        case 38..<63: return "battery.50"
        case 13..<38: return "battery.25"
        default: return "battery.0"
        }
    }
}
