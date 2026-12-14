// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import SwiftUI
import iBatteryCore

struct ScheduleSummarySection: View {
    let viewModel: AppViewModel
    let onOpenSchedules: () -> Void

    private var l: LocalizationManager { viewModel.localization }
    private var state: CoordinatorState { viewModel.state }

    private static let tossBlue = Color(red: 49 / 255, green: 130 / 255, blue: 246 / 255)

    var body: some View {
        Button(action: onOpenSchedules) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Self.tossBlue.opacity(0.12))
                    .frame(width: 30, height: 30)
                    .overlay {
                        Image(systemName: "calendar.badge.clock")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Self.tossBlue)
                    }

                VStack(alignment: .leading, spacing: 2) {
                    Text(primarySummaryText)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    if state.policy.activeOccurrence != nil, state.nextOccurrence != nil {
                        Text(nextSummaryText)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.manageSchedules(l))
    }

    private var primarySummaryText: String {
        if let active = state.policy.activeOccurrence {
            return L10n.activeRuleSummary(active, l)
        }
        if let next = state.nextOccurrence {
            return L10n.nextRuleSummary(next, l)
        }
        return L10n.manageSchedules(l)
    }

    private var nextSummaryText: String {
        if let next = state.nextOccurrence {
            return L10n.nextRuleSummary(next, l)
        }
        return L10n.noUpcomingSchedule(l)
    }
}
