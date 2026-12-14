// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import SwiftUI
import iBatteryCore

struct ChargeControlSection: View {
    let viewModel: AppViewModel

    private var l: LocalizationManager { viewModel.localization }
    private var state: CoordinatorState { viewModel.state }

    private var sliderBounds: ClosedRange<Double> {
        let supported = state.capabilities.supportedLimits
        if state.capabilities.mode.canControl,
           let minVal = supported.first,
           let maxVal = supported.last,
           minVal < maxVal {
            return Double(minVal)...Double(maxVal)
        }
        return Double(UserSettings.limitRange.lowerBound)...Double(UserSettings.limitRange.upperBound)
    }

    private var sliderBinding: Binding<Double> {
        Binding(
            get: {
                let raw = Double(state.settings.defaultLimit)
                return min(max(raw, sliderBounds.lowerBound), sliderBounds.upperBound)
            },
            set: { newValue in
                let rounded = Int((newValue / 5.0).rounded() * 5.0)
                let snapped = state.capabilities.nearestSupportedLimit(to: rounded) ?? rounded
                viewModel.setDefaultLimit(snapped)
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L10n.defaultLimitLabel(l))
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text(L10n.percentage(state.settings.defaultLimit, l))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }

            VStack(spacing: 4) {
                Slider(value: sliderBinding, in: sliderBounds, step: 5)
                    .accessibilityLabel(L10n.accessibilityLimitSlider(l))
                    .accessibilityValue(L10n.percentage(state.settings.defaultLimit, l))

                HStack {
                    Text(L10n.percentage(Int(sliderBounds.lowerBound), l))
                    Spacer()
                    Text(L10n.percentage(Int(sliderBounds.upperBound), l))
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            }

            if let target = state.targetLimit, target != state.policy.requestedLimit {
                Text(L10n.snappedNotice(requested: state.policy.requestedLimit, applied: target, l))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()

            boostControlView
        }
        .padding(12)
        .background(.background.opacity(0.7), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
        )
    }

    @ViewBuilder
    private var boostControlView: some View {
        switch state.boost {
        case .active:
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "bolt.fill")
                        .foregroundStyle(.blue)
                    Text(L10n.boostActiveBanner(l))
                        .font(.caption.weight(.medium))
                    Spacer()
                }
                Button(role: .cancel) {
                    viewModel.cancelBoost()
                } label: {
                    Label(L10n.boostCancel(l), systemImage: "xmark.circle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
            }

        case .starting:
            VStack(spacing: 8) {
                Button {} label: {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.small)
                        Text(L10n.boostStarting(l))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(true)

                Button(role: .cancel) {
                    viewModel.cancelBoost()
                } label: {
                    Text(L10n.boostCancel(l))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

        case .inactive:
            VStack(alignment: .leading, spacing: 6) {
                Button {
                    viewModel.startBoost()
                } label: {
                    Label(L10n.boostStart(l), systemImage: "bolt.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!viewModel.boostManager.canStartBoost)
                .accessibilityHint(L10n.accessibilityBoostHint(l))

                if let reason = disabledBoostReason {
                    Text(reason)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var disabledBoostReason: String? {
        guard !viewModel.boostManager.canStartBoost else { return nil }
        if !state.capabilities.mode.canControl {
            return L10n.boostDisabledReadOnly(l)
        }
        if state.battery?.isFull == true {
            return L10n.boostDisabledFull(l)
        }
        return nil
    }
}
