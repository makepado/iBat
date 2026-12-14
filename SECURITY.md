# Security Policy

## Security Architecture

iBattery separates its unprivileged user interface (`iBattery.app`) from hardware writes (`io.github.makepado.iBattery.helper`) via `SMAppService.daemon` and XPC:

- **Code-Signing Verification**: The privileged helper inspects its own Apple Developer Team ID (`kSecCodeInfoTeamIdentifier`) at startup. If unsigned or ad-hoc signed, it refuses **all** XPC connections. When Team-signed, it enforces `NSXPCConnection.setCodeSigningRequirement` matching `anchor apple generic`, bundle ID `io.github.makepado.iBattery`, and the helper's own Team ID.
- **Minimal Attack Surface**: [`HelperXPCProtocol`](Shared/HelperXPCProtocol.swift) exposes only capability probing, boolean charge-gate read/write, and default restoration. It does not accept SMC key names, shell commands, or file paths.
- **No Network Access**: Neither the app nor the helper makes network requests.
- **Fail-Safe Reset**: The helper restores default charging when the XPC client disconnects or when receiving `SIGTERM` / `SIGINT`.

## Supported Versions

Security fixes apply to the `main` branch and the most recent release tag.

## Reporting a Vulnerability

Please **do not** open a public GitHub issue for security vulnerabilities, privilege-escalation vectors, or XPC bypasses.

Instead, report vulnerabilities privately through **GitHub Security Advisories** on the repository (`Security → Advisories → Report a vulnerability`), including:
- Steps to reproduce or proof-of-concept details
- Affected macOS version and build configuration (signed vs. unsigned)
- Potential impact assessment

Reports will be acknowledged and investigated before any public disclosure or patch release.
