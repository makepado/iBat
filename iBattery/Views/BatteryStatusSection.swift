// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import SwiftUI
import iBatteryCore

struct BatteryStatusSection: View {
    let viewModel: AppViewModel

    private var l: LocalizationManager { viewModel.localization }
    private var state: CoordinatorState { viewModel.state }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                HStack(spacing: 8) {
                    Image(systemName: batterySymbolName)
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(batteryTint)
                        .symbolRenderingMode(.hierarchical)

                    Text(percentageText)
                        .font(.system(size: 28, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text(chargingStateText)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)

                    HStack(spacing: 4) {
                        Image(systemName: state.battery?.isPluggedIn == true ? "powerplug.fill" : "battery.100")
                            .font(.caption2)
                        Text(connectionText)
                            .font(.caption)
                    }
                    .foregroundStyle(.secondary)
                }
            }

            Divider()

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.requestedLimitLabel(l))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        Text(L10n.percentage(state.policy.requestedLimit, l))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                        Text(L10n.policySource(state.policy.source, l))
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(policyPillColor.opacity(0.14), in: Capsule())
                            .foregroundStyle(policyPillColor)
                    }
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text(L10n.appliedLimitLabel(l))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    confirmedLimitView
                }
            }

            if case let .readOnly(reason) = state.hardware {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "info.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.top, 1)
                        Text(L10n.unsupportedMessage(reason, l))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if reason == .helperUnavailable {
                        Button(L10n.helperEnable(l)) {
                            Task { await viewModel.installHelper() }
                        }
                        .controlSize(.small)
                    } else if reason == .helperRequiresApproval {
                        Button(L10n.helperOpenLoginItems(l)) {
                            viewModel.openLoginItemsSettings()
                        }
                        .controlSize(.small)
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
            }

            if case let .failed(_, error) = state.hardware {
                HStack(alignment: .center, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                    Text(L10n.hardwareError(error, l))
                        .font(.caption)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Button(L10n.retry(l)) {
                        Task { await viewModel.retryHardware() }
                    }
                    .controlSize(.small)
                }
                .padding(8)
                .background(Color.red.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(12)
        .background(.background.opacity(0.7), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
        )
    }

    @ViewBuilder
    private var confirmedLimitView: some View {
        switch state.hardware {
        case let .confirmed(applied):
            HStack(spacing: 4) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.green)
                Text(L10n.percentage(applied.limit, l))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }
        case let .applying(limit):
            HStack(spacing: 4) {
                ProgressView()
                    .controlSize(.mini)
                Text(L10n.applyingLimit(limit, l))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        case .unknown, .readOnly, .failed:
            Text(L10n.limitNotApplied(l))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
        }
    }

    private var percentageText: String {
        guard let battery = state.battery else { return "—" }
        return L10n.percentage(battery.percentage, l)
    }

    private var connectionText: String {
        guard let battery = state.battery else { return L10n.batteryUnavailable(l) }
        return battery.isPluggedIn ? L10n.acConnected(l) : L10n.onBattery(l)
    }

    private var chargingStateText: String {
        guard let battery = state.battery else { return L10n.batteryUnavailable(l) }
        if battery.isFull { return L10n.stateCharged(l) }
        if battery.isCharging { return L10n.stateCharging(l) }
        if !battery.isPluggedIn { return L10n.stateDischarging(l) }
        if let confirmed = state.hardware.confirmedLimit, confirmed < 100, battery.percentage >= confirmed {
            return L10n.statePausedAtLimit(l)
        }
        return L10n.stateNotCharging(l)
    }

    private var batterySymbolName: String {
        guard let battery = state.battery else { return "battery.0" }
        if battery.isCharging || (battery.isPluggedIn && state.boost.isActive) {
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

    private var batteryTint: Color {
        guard let battery = state.battery else { return .secondary }
        if state.boost.isActive { return .blue }
        if battery.isCharging { return .green }
        if battery.percentage <= 15 && !battery.isPluggedIn { return .red }
        return .primary
    }

    private var policyPillColor: Color {
        switch state.policy.source {
        case .boost: return .blue
        case .schedule: return .indigo
        case .defaultLimit: return .secondary
        }
    }
}
