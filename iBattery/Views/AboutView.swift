// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import SwiftUI

struct AboutView: View {
    let viewModel: AppViewModel

    private var l: LocalizationManager { viewModel.localization }
    private var d: DeviceDiagnostics { viewModel.diagnostics }

    var body: some View {
        VStack(spacing: 12) {
            Spacer()

            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 68, height: 68)

            Text(L10n.appName(l))
                .font(.title2.weight(.semibold))

            Text(L10n.aboutTagline(l))
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text(L10n.aboutVersion(version: d.appVersion, build: d.buildNumber, l))
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()

            Divider()
                .frame(maxWidth: 320)

            VStack(spacing: 6) {
                Text(L10n.aboutLicense(l))
                    .font(.caption.weight(.medium))
                Text(L10n.aboutCopyright(l))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(L10n.aboutPrivacy(l))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
            }

            if let repoURL = URL(string: "https://github.com/makepado/iBat") {
                Link(L10n.aboutRepository(l), destination: repoURL)
                    .font(.caption)
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}
