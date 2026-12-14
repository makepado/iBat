// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import ServiceManagement
import SwiftUI
import iBatteryCore

public enum SettingsTab: String, CaseIterable, Identifiable {
    case general
    case schedule
    case language
    case compatibility
    case about

    public var id: String { rawValue }
}

struct SettingsView: View {
    let viewModel: AppViewModel
    @Binding var selectedTab: SettingsTab

    private var l: LocalizationManager { viewModel.localization }

    var body: some View {
        TabView(selection: $selectedTab) {
            generalTab
                .tabItem {
                    Label(L10n.tabGeneral(l), systemImage: "gearshape")
                }
                .tag(SettingsTab.general)

            ScheduleListView(viewModel: viewModel)
                .tabItem {
                    Label(L10n.tabSchedule(l), systemImage: "calendar.badge.clock")
                }
                .tag(SettingsTab.schedule)

            languageTab
                .tabItem {
                    Label(L10n.tabLanguage(l), systemImage: "globe")
                }
                .tag(SettingsTab.language)

            CompatibilityView(viewModel: viewModel)
                .tabItem {
                    Label(L10n.tabCompatibility(l), systemImage: "cpu")
                }
                .tag(SettingsTab.compatibility)

            AboutView(viewModel: viewModel)
                .tabItem {
                    Label(L10n.tabAbout(l), systemImage: "info.circle")
                }
                .tag(SettingsTab.about)
        }
        .padding(16)
        .frame(width: 560, height: 440)
        .environment(\.locale, l.effectiveLocale)
    }

    private var generalTab: some View {
        Form {
            Section {
                HStack {
                    Text(L10n.defaultLimitLabel(l))
                    Spacer()
                    Text(L10n.percentage(viewModel.state.settings.defaultLimit, l))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }

                Slider(
                    value: Binding(
                        get: { Double(viewModel.state.settings.defaultLimit) },
                        set: { viewModel.setDefaultLimit(Int(($0 / 5.0).rounded() * 5.0)) }
                    ),
                    in: Double(UserSettings.limitRange.lowerBound)...Double(UserSettings.limitRange.upperBound),
                    step: 5
                )
                .accessibilityLabel(L10n.accessibilityLimitSlider(l))
            }

            Section {
                Toggle(
                    L10n.launchAtLogin(l),
                    isOn: Binding(
                        get: { viewModel.state.settings.launchAtLogin },
                        set: { viewModel.setLaunchAtLogin($0) }
                    )
                )
            }

            Section {
                Toggle(
                    L10n.hardwareControlToggle(l),
                    isOn: Binding(
                        get: { viewModel.state.settings.hardwareControlEnabled },
                        set: { newValue in
                            Task { await viewModel.setHardwareControlEnabled(newValue) }
                        }
                    )
                )

                Text(L10n.hardwareControlDescription(l))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack {
                    Text(L10n.compatibilityHelperStatus(l))
                    Spacer()
                    Text(helperStatusLabel)
                        .foregroundStyle(.secondary)
                }

                HStack {
                    Spacer()
                    switch viewModel.helperStatus {
                    case .enabled:
                        Button(L10n.helperRemove(l), role: .destructive) {
                            Task { await viewModel.uninstallHelper() }
                        }
                    case .requiresApproval:
                        Button(L10n.helperOpenLoginItems(l)) {
                            viewModel.openLoginItemsSettings()
                        }
                    case .notRegistered, .notFound:
                        Button(L10n.helperEnable(l)) {
                            Task { await viewModel.installHelper() }
                        }
                    @unknown default:
                        Button(L10n.helperEnable(l)) {
                            Task { await viewModel.installHelper() }
                        }
                    }
                }
            }

            Section {
                Toggle(
                    L10n.simulationToggle(l),
                    isOn: Binding(
                        get: { viewModel.isSimulationMode },
                        set: { newValue in
                            Task { await viewModel.setSimulationMode(newValue) }
                        }
                    )
                )

                Text(L10n.simulationDescription(l))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let error = viewModel.lastActionError {
                Section {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var languageTab: some View {
        Form {
            Section {
                Picker(
                    L10n.languagePickerLabel(l),
                    selection: Binding(
                        get: { viewModel.localization.language },
                        set: { viewModel.setLanguage($0) }
                    )
                ) {
                    ForEach(AppLanguage.allCases, id: \.self) { lang in
                        Text(L10n.languageName(lang, l)).tag(lang)
                    }
                }
                .pickerStyle(.radioGroup)
            }

            Section {
                Text(L10n.languageRestartNote(l))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var helperStatusLabel: String {
        switch viewModel.helperStatus {
        case .enabled: return L10n.helperStatusEnabled(l)
        case .requiresApproval: return L10n.helperStatusRequiresApproval(l)
        case .notRegistered, .notFound: return L10n.helperStatusNotRegistered(l)
        @unknown default: return L10n.helperStatusNotRegistered(l)
        }
    }
}
