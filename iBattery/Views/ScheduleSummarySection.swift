// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import SwiftUI
import iBatteryCore

struct ScheduleSummarySection: View {
    let viewModel: AppViewModel
    let onOpenSchedules: () -> Void

    private var l: LocalizationManager { viewModel.localization }
    private var state: CoordinatorState { viewModel.state }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.activeScheduleLabel(l))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(activeSummaryText)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Spacer()
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.nextScheduleLabel(l))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(nextSummaryText)
                        .font(.caption)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Spacer()
                Button(L10n.manageSchedules(l)) {
                    onOpenSchedules()
                }
                .controlSize(.small)
            }
        }
        .padding(12)
        .background(.background.opacity(0.7), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
        )
    }

    private var activeSummaryText: String {
        if let active = state.policy.activeOccurrence {
            return L10n.activeRuleSummary(active, l)
        }
        return L10n.noActiveSchedule(l)
    }

    private var nextSummaryText: String {
        if let next = state.nextOccurrence {
            return L10n.nextRuleSummary(next, l)
        }
        return L10n.noUpcomingSchedule(l)
    }
}
