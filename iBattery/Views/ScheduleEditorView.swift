// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import SwiftUI
import iBatteryCore

struct ScheduleListView: View {
    let viewModel: AppViewModel
    @State private var editingRule: ScheduleRule?
    @State private var isCreatingNew = false

    private var l: LocalizationManager { viewModel.localization }
    private var rules: [ScheduleRule] { viewModel.scheduleManager.rules }

    var body: some View {
        VStack(spacing: 0) {
            if rules.isEmpty {
                ContentUnavailableView {
                    Label(L10n.scheduleEmptyTitle(l), systemImage: "calendar.badge.clock")
                } description: {
                    Text(L10n.scheduleEmptySubtitle(l))
                } actions: {
                    Button(L10n.scheduleAddRule(l)) {
                        isCreatingNew = true
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(rules) { rule in
                        ruleRow(rule)
                    }
                }
                .listStyle(.inset)
            }

            Divider()

            HStack {
                Text(L10n.scheduleTimezoneNote(l.effectiveCalendar.timeZone.identifier, l))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    isCreatingNew = true
                } label: {
                    Label(L10n.scheduleAddRule(l), systemImage: "plus")
                }
            }
            .padding(.top, 10)
        }
        .sheet(isPresented: $isCreatingNew) {
            ScheduleEditorSheet(
                viewModel: viewModel,
                editor: ScheduleEditorViewModel(
                    rule: nil,
                    existingRules: rules,
                    calendar: l.effectiveCalendar
                )
            )
        }
        .sheet(item: $editingRule) { rule in
            ScheduleEditorSheet(
                viewModel: viewModel,
                editor: ScheduleEditorViewModel(
                    rule: rule,
                    existingRules: rules,
                    calendar: l.effectiveCalendar
                )
            )
        }
    }

    private func ruleRow(_ rule: ScheduleRule) -> some View {
        HStack(spacing: 12) {
            Toggle(
                "",
                isOn: Binding(
                    get: { rule.isEnabled },
                    set: { enabled in
                        _ = viewModel.scheduleManager.setEnabled(id: rule.id, enabled: enabled)
                    }
                )
            )
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
            .accessibilityLabel(L10n.scheduleEnabled(l))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(l.weekdayList(rule.weekdays))
                        .font(.subheadline.weight(.medium))
                    if rule.crossesMidnight {
                        Text(L10n.scheduleNextDayBadge(l))
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.indigo.opacity(0.14), in: Capsule())
                            .foregroundStyle(.indigo)
                    }
                }

                Text("\(l.formatTimeOfDay(rule.start)) – \(l.formatTimeOfDay(rule.end))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Spacer()

            Text(L10n.percentage(rule.targetLimit, l))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.accentColor.opacity(0.12), in: Capsule())

            Button(L10n.scheduleEdit(l)) {
                editingRule = rule
            }
            .controlSize(.small)

            Button(role: .destructive) {
                viewModel.scheduleManager.delete(id: rule.id)
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(L10n.scheduleDelete(l))
        }
        .padding(.vertical, 4)
        .opacity(rule.isEnabled ? 1.0 : 0.6)
    }
}

struct ScheduleEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: AppViewModel
    @State var editor: ScheduleEditorViewModel

    private var l: LocalizationManager { viewModel.localization }
    private var orderedWeekdays: [Weekday] { Weekday.ordered(for: l.effectiveCalendar) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(editor.isEditing ? L10n.scheduleEditorEditTitle(l) : L10n.scheduleEditorNewTitle(l))
                .font(.headline)

            Form {
                Toggle(L10n.scheduleEnabled(l), isOn: $editor.isEnabled)

                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.scheduleWeekdays(l))
                    HStack(spacing: 6) {
                        ForEach(orderedWeekdays, id: \.self) { day in
                            let selected = editor.weekdays.contains(day)
                            Button {
                                editor.toggleWeekday(day)
                            } label: {
                                Text(l.shortWeekdaySymbol(for: day))
                                    .font(.caption.weight(.semibold))
                                    .frame(minWidth: 34, minHeight: 26)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(selected ? .accentColor : .secondary.opacity(0.25))
                            .foregroundStyle(selected ? Color.white : Color.primary)
                        }
                    }
                }

                DatePicker(L10n.scheduleStartTime(l), selection: $editor.startDate, displayedComponents: .hourAndMinute)

                HStack {
                    DatePicker(L10n.scheduleEndTime(l), selection: $editor.endDate, displayedComponents: .hourAndMinute)
                    if editor.crossesMidnight {
                        Text(L10n.scheduleNextDayBadge(l))
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.indigo.opacity(0.14), in: Capsule())
                            .foregroundStyle(.indigo)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(L10n.scheduleTargetLimit(l))
                        Spacer()
                        Text(L10n.percentage(editor.targetLimit, l))
                            .monospacedDigit()
                            .fontWeight(.semibold)
                    }
                    Slider(
                        value: Binding(
                            get: { Double(editor.targetLimit) },
                            set: { editor.targetLimit = Int(($0 / 5.0).rounded() * 5.0) }
                        ),
                        in: Double(UserSettings.limitRange.lowerBound)...Double(UserSettings.limitRange.upperBound),
                        step: 5
                    )
                }
            }
            .formStyle(.grouped)

            if !editor.validationIssues.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(editor.validationIssues.enumerated()), id: \.offset) { _, issue in
                        Label(L10n.scheduleIssue(issue, l), systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
            }

            HStack {
                Spacer()
                Button(L10n.scheduleCancel(l)) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button(L10n.scheduleSave(l)) {
                    if case .saved = viewModel.scheduleManager.save(editor.draftRule) {
                        dismiss()
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!editor.canSave)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 440)
        .environment(\.locale, l.effectiveLocale)
    }
}
