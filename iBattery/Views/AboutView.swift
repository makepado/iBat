// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import SwiftUI

struct AboutView: View {
    let viewModel: AppViewModel

    private var l: LocalizationManager { viewModel.localization }
    private var d: DeviceDiagnostics { viewModel.diagnostics }

    private static let tossBlue = Color(red: 49 / 255, green: 130 / 255, blue: 246 / 255)

    var body: some View {
        VStack(spacing: 12) {
            Spacer(minLength: 4)

            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 56, height: 56)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(L10n.appName(l))
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(.primary)

                        Text(L10n.aboutVersion(version: d.appVersion, build: d.buildNumber, l))
                            .font(.system(size: 11, weight: .semibold))
                            .monospacedDigit()
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Self.tossBlue.opacity(0.12), in: Capsule())
                            .foregroundStyle(Self.tossBlue)
                    }

                    Text(L10n.aboutTagline(l))
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }
            .padding(18)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Self.tossBlue.opacity(0.12))
                        .frame(width: 28, height: 28)
                        .overlay {
                            Image(systemName: "doc.text.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Self.tossBlue)
                        }

                    Text(L10n.aboutLicense(l))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.primary)
                }

                HStack(alignment: .top, spacing: 10) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.green.opacity(0.12))
                        .frame(width: 28, height: 28)
                        .overlay {
                            Image(systemName: "lock.shield.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.green)
                        }

                    Text(L10n.aboutPrivacy(l))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

            if let repoURL = URL(string: "https://github.com/makepado/iBat") {
                Link(destination: repoURL) {
                    HStack {
                        Text(L10n.aboutRepository(l))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Self.tossBlue)

                        Spacer()

                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Self.tossBlue)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 4)

            Text(L10n.aboutCopyright(l))
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: 420)
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
