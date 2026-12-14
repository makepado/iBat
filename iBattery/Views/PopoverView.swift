// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import SwiftUI
import iBatteryCore

struct PopoverView: View {
    let viewModel: AppViewModel
    let onOpenSettings: (SettingsTab) -> Void
    let onQuit: () -> Void

    private var l: LocalizationManager { viewModel.localization }

    var body: some View {
        VStack(spacing: 12) {
            headerView
            BatteryStatusSection(viewModel: viewModel)
            ChargeControlSection(viewModel: viewModel)
            ScheduleSummarySection(viewModel: viewModel) {
                onOpenSettings(.schedule)
            }
        }
        .padding(14)
        .frame(width: 340)
        .environment(\.locale, l.effectiveLocale)
    }

    private var headerView: some View {
        HStack(spacing: 8) {
            Image(systemName: "bolt.batteryblock.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.tint)

            Text(L10n.appName(l))
                .font(.headline)

            if viewModel.isSimulationMode {
                Text(L10n.simulatedBadge(l))
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.orange.opacity(0.18), in: Capsule())
                    .foregroundStyle(.orange)
            } else if !viewModel.state.capabilities.mode.canControl {
                Text(L10n.readOnlyBadge(l))
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.15), in: Capsule())
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                onOpenSettings(.general)
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.borderless)
            .help(L10n.settings(l))
            .accessibilityLabel(L10n.accessibilitySettingsButton(l))
            .keyboardShortcut(",", modifiers: .command)

            Button {
                onQuit()
            } label: {
                Image(systemName: "power")
            }
            .buttonStyle(.borderless)
            .help(L10n.quit(l))
            .accessibilityLabel(L10n.accessibilityQuitButton(l))
            .keyboardShortcut("q", modifiers: .command)
        }
    }
}
