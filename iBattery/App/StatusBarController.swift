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
    private var globalClickMonitor: Any?
    private var localClickMonitor: Any?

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
            button.imagePosition = .imageOnly
        }

        refreshStatusItem()
    }

    public func refreshStatusItem() {
        guard let button = statusItem.button else { return }
        let state = viewModel.state
        let l = viewModel.localization

        let accessibilityText: String
        let percentage: Int?
        let tintColor: NSColor?

        if let battery = state.battery {
            percentage = battery.percentage
            accessibilityText = L10n.accessibilityMenuBarStatus(battery.percentage, l)
            if battery.isPluggedIn && state.boost.isActive {
                tintColor = .systemOrange
            } else if battery.isCharging {
                tintColor = .systemGreen
            } else {
                tintColor = nil
            }
        } else {
            percentage = nil
            accessibilityText = L10n.accessibilityMenuBarUnknown(l)
            tintColor = nil
        }

        button.image = makeRingImage(percentage: percentage)
        button.contentTintColor = tintColor
        button.title = ""
        button.toolTip = accessibilityText
        button.setAccessibilityLabel(accessibilityText)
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
        popover.contentViewController?.view.window?.makeKey()
        installClickMonitors()
    }

    public func popoverDidClose(_ notification: Notification) {
        removeClickMonitors()
        // Release SwiftUI hosting tree while closed to keep idle memory/CPU near zero.
        popover.contentViewController = nil
    }

    private func installClickMonitors() {
        removeClickMonitors()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.popover.isShown else { return }
                self.popover.performClose(nil)
            }
        }
        localClickMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] event in
            guard let self, self.popover.isShown else { return event }
            let popoverWindow = self.popover.contentViewController?.view.window
            let statusWindow = self.statusItem.button?.window
            if event.window !== popoverWindow && event.window !== statusWindow {
                self.popover.performClose(nil)
            }
            return event
        }
    }

    private func removeClickMonitors() {
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
            self.globalClickMonitor = nil
        }
        if let localClickMonitor {
            NSEvent.removeMonitor(localClickMonitor)
            self.localClickMonitor = nil
        }
    }

    private func makeRingImage(percentage: Int?) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let clamped = percentage.map { max(0, min(100, $0)) }
        let label = clamped.map(String.init) ?? "?"
        let font = ringFont(for: label)

        let image = NSImage(size: size, flipped: false) { rect in
            let center = NSPoint(x: rect.midX, y: rect.midY)
            let lineWidth: CGFloat = 1.5
            let radius: CGFloat = 7.5

            let trackPath = NSBezierPath()
            trackPath.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
            trackPath.lineWidth = lineWidth
            NSColor.black.withAlphaComponent(0.24).setStroke()
            trackPath.stroke()

            if let clamped, clamped > 0 {
                let sweep = 360.0 * CGFloat(clamped) / 100.0
                let progressPath = NSBezierPath()
                progressPath.appendArc(
                    withCenter: center,
                    radius: radius,
                    startAngle: 90,
                    endAngle: 90 - sweep,
                    clockwise: true
                )
                progressPath.lineWidth = lineWidth
                progressPath.lineCapStyle = .round
                NSColor.black.setStroke()
                progressPath.stroke()
            }

            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: NSColor.black,
            ]
            let attributed = NSAttributedString(string: label, attributes: attributes)
            let line = CTLineCreateWithAttributedString(attributed)
            let glyphBounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            if let ctx = NSGraphicsContext.current?.cgContext {
                ctx.textMatrix = .identity
                ctx.textPosition = CGPoint(
                    x: center.x - glyphBounds.midX,
                    y: center.y - glyphBounds.midY
                )
                CTLineDraw(line, ctx)
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    private func ringFont(for label: String) -> NSFont {
        if label.count == 3 {
            let base = NSFont.systemFont(ofSize: 7.2, weight: .bold)
            let desc = base.fontDescriptor.addingAttributes([
                .traits: [
                    NSFontDescriptor.TraitKey.weight: NSFont.Weight.bold,
                    NSFontDescriptor.TraitKey.width: NSFont.Width.condensed,
                ]
            ])
            return NSFont(descriptor: desc, size: 7.2) ?? base
        }
        return NSFont.monospacedDigitSystemFont(
            ofSize: label.count == 1 ? 9.5 : 8.5,
            weight: .bold
        )
    }
}
