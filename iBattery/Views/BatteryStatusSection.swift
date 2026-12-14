// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import SwiftUI
import iBatteryCore

struct BatteryStatusSection: View {
    let viewModel: AppViewModel

    private var l: LocalizationManager { viewModel.localization }
    private var state: CoordinatorState { viewModel.state }

    private static let tossBlue = Color(red: 49 / 255, green: 130 / 255, blue: 246 / 255)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(percentageText)
                        .font(.system(size: 36, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)

                    Text(chargingStateText)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(statusHighlightColor)
                }

                Spacer()

                Image(systemName: state.battery?.isPluggedIn == true ? "powerplug.fill" : "battery.100")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
                    .background(Color.primary.opacity(0.05), in: Circle())
                    .help(connectionText)
            }

            batteryProgressBar

            if case let .readOnly(reason) = state.hardware {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "info.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .padding(.top, 1)
                        Text(L10n.unsupportedMessage(reason, l))
                            .font(.system(size: 11.5))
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
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            if case let .failed(_, error) = state.hardware {
                HStack(alignment: .center, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.red)
                    Text(L10n.hardwareError(error, l))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Button(L10n.retry(l)) {
                        Task { await viewModel.retryHardware() }
                    }
                    .controlSize(.small)
                }
                .padding(10)
                .background(Color.red.opacity(0.09), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .padding(16)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var batteryProgressBar: some View {
        let fraction = CGFloat(max(0, min(100, state.battery?.percentage ?? 0))) / 100.0
        let limitFraction = CGFloat(max(0, min(100, state.policy.requestedLimit))) / 100.0

        return GeometryReader { geo in
            let width = geo.size.width
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.08))
                    .frame(height: 8)

                Capsule()
                    .fill(progressBarColor)
                    .frame(width: max(8, width * fraction), height: 8)

                if state.policy.requestedLimit < 100 {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(Color.primary.opacity(0.45))
                        .frame(width: 2.5, height: 12)
                        .offset(x: max(0, min(width - 2.5, width * limitFraction - 1.25)))
                }
            }
            .frame(maxHeight: .infinity, alignment: .center)
        }
        .frame(height: 12)
    }

    private var progressBarColor: Color {
        if state.boost.isActive { return Self.tossBlue }
        if state.battery?.isCharging == true { return .green }
        if let pct = state.battery?.percentage, pct <= 20 { return .red }
        return Self.tossBlue
    }

    private var statusHighlightColor: Color {
        if state.boost.isActive { return Self.tossBlue }
        if state.battery?.isCharging == true { return .green }
        return .secondary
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
}
