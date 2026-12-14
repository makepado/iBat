// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import ServiceManagement
import SwiftUI
import iBatteryCore

struct CompatibilityView: View {
    let viewModel: AppViewModel

    private var l: LocalizationManager { viewModel.localization }
    private var d: DeviceDiagnostics { viewModel.diagnostics }
    private var caps: HardwareCapabilities { viewModel.state.capabilities }

    var body: some View {
        Form {
            Section {
                labeledRow(L10n.compatibilityModel(l), d.modelIdentifier)
                labeledRow(L10n.compatibilityArchitecture(l), d.architecture)
                labeledRow(L10n.compatibilityMacOSVersion(l), d.macOSVersion)
                labeledRow(L10n.compatibilityCodeSigning(l), signingDescription)
                labeledRow(L10n.compatibilityHelperStatus(l), helperStatusDescription)
            }

            Section {
                labeledRow(
                    L10n.compatibilityControlMode(l),
                    caps.mode.canControl ? L10n.compatibilityModeReadWrite(l) : L10n.compatibilityModeReadOnly(l)
                )
                labeledRow(L10n.compatibilityBackend(l), caps.backendIdentifier)
                labeledRow(L10n.compatibilitySupportedLimits(l), supportedLimitsDescription)

                if case let .readOnly(reason) = caps.mode {
                    Text(L10n.unsupportedMessage(reason, l))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Text(L10n.compatibilityMacOSNote(l))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack {
                    Spacer()
                    Button(L10n.compatibilityRefresh(l)) {
                        Task { await viewModel.retryHardware() }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .task {
            await viewModel.retryHardware()
        }
    }

    private func labeledRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
    }

    private var signingDescription: String {
        if let team = d.signingTeamID {
            return L10n.compatibilitySigningTeam(team, l)
        }
        return L10n.compatibilitySigningAdHoc(l)
    }

    private var helperStatusDescription: String {
        switch viewModel.helperStatus {
        case .enabled: return L10n.helperStatusEnabled(l)
        case .requiresApproval: return L10n.helperStatusRequiresApproval(l)
        case .notRegistered, .notFound: return L10n.helperStatusNotRegistered(l)
        @unknown default: return L10n.helperStatusNotRegistered(l)
        }
    }

    private var supportedLimitsDescription: String {
        guard caps.mode.canControl, let first = caps.supportedLimits.first, let last = caps.supportedLimits.last else {
            return L10n.compatibilitySupportedLimitsNone(l)
        }
        return "\(L10n.percentage(first, l)) – \(L10n.percentage(last, l))"
    }
}
