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

    private static let tossBlue = Color(red: 49 / 255, green: 130 / 255, blue: 246 / 255)
    private static let limitPresets = [60, 80, 100]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(L10n.defaultLimitLabel(l))
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                HStack(spacing: 6) {
                    if case .applying = state.hardware {
                        ProgressView()
                            .controlSize(.mini)
                    }
                    Text(L10n.percentage(state.settings.defaultLimit, l))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Self.tossBlue)
                        .monospacedDigit()
                }
            }

            HStack(spacing: 8) {
                ForEach(Self.limitPresets, id: \.self) { preset in
                    let isSelected = state.settings.defaultLimit == preset
                    Button {
                        let snapped = state.capabilities.nearestSupportedLimit(to: preset) ?? preset
                        viewModel.setDefaultLimit(snapped)
                    } label: {
                        Text(L10n.percentage(preset, l))
                            .font(.system(size: 12, weight: .semibold))
                            .monospacedDigit()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(
                                isSelected ? Self.tossBlue.opacity(0.14) : Color.primary.opacity(0.05),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                            .foregroundStyle(isSelected ? Self.tossBlue : .secondary)
                    }
                    .buttonStyle(.plain)
                }
            }

            Slider(value: sliderBinding, in: sliderBounds, step: 5)
                .tint(Self.tossBlue)
                .accessibilityLabel(L10n.accessibilityLimitSlider(l))
                .accessibilityValue(L10n.percentage(state.settings.defaultLimit, l))

            boostControlView
        }
        .padding(16)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    @ViewBuilder
    private var boostControlView: some View {
        switch state.boost {
        case .active:
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Self.tossBlue)
                    Text(L10n.boostActiveBanner(l))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Self.tossBlue)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Self.tossBlue.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                Button(role: .cancel) {
                    viewModel.cancelBoost()
                } label: {
                    Label(L10n.boostCancel(l), systemImage: "xmark.circle")
                        .font(.system(size: 12.5, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
            }

        case .starting:
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.small)
                    Text(L10n.boostStarting(l))
                        .font(.system(size: 13, weight: .semibold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Self.tossBlue.opacity(0.65), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .foregroundStyle(.white)

                Button(role: .cancel) {
                    viewModel.cancelBoost()
                } label: {
                    Text(L10n.boostCancel(l))
                        .font(.system(size: 12, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
            }

        case .inactive:
            let enabled = viewModel.boostManager.canStartBoost
            Button {
                viewModel.startBoost()
            } label: {
                Label(L10n.boostStart(l), systemImage: "bolt.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(
                        enabled ? Self.tossBlue : Color.primary.opacity(0.08),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                    .foregroundStyle(enabled ? .white : .secondary)
            }
            .buttonStyle(.plain)
            .disabled(!enabled)
            .accessibilityHint(L10n.accessibilityBoostHint(l))
        }
    }
}
