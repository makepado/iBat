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
        .padding(16)
        .frame(width: 320)
        .environment(\.locale, l.effectiveLocale)
    }

    private var headerView: some View {
        HStack(spacing: 8) {
            Text(L10n.appName(l))
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.primary)

            if !viewModel.state.capabilities.mode.canControl {
                Text(L10n.readOnlyBadge(l))
                    .font(.system(size: 10, weight: .semibold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.secondary.opacity(0.14), in: Capsule())
                    .foregroundStyle(.secondary)
            }

            Spacer()

            HStack(spacing: 4) {
                Button {
                    onOpenSettings(.general)
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .background(Color.primary.opacity(0.05), in: Circle())
                }
                .buttonStyle(.plain)
                .help(L10n.settings(l))
                .accessibilityLabel(L10n.accessibilitySettingsButton(l))
                .keyboardShortcut(",", modifiers: .command)

                Button {
                    onQuit()
                } label: {
                    Image(systemName: "power")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .background(Color.primary.opacity(0.05), in: Circle())
                }
                .buttonStyle(.plain)
                .help(L10n.quit(l))
                .accessibilityLabel(L10n.accessibilityQuitButton(l))
                .keyboardShortcut("q", modifiers: .command)
            }
        }
        .padding(.horizontal, 2)
    }
}
