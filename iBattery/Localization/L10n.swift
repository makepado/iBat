// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation
import iBatteryCore

/// Typed wrapper around `Localizable.xcstrings` keys so every user-visible
/// string is localized and statically checked against the String Catalog.
@MainActor
public enum L10n {
    public static func appName(_ m: LocalizationManager) -> String {
        m.text("app.name", defaultValue: "iBattery")
    }

    public static func settings(_ m: LocalizationManager) -> String {
        m.text("app.settings", defaultValue: "Settings…")
    }

    public static func quit(_ m: LocalizationManager) -> String {
        m.text("app.quit", defaultValue: "Quit iBattery")
    }

    public static func simulatedBadge(_ m: LocalizationManager) -> String {
        m.text("badge.simulated", defaultValue: "Simulated")
    }

    public static func readOnlyBadge(_ m: LocalizationManager) -> String {
        m.text("badge.read_only", defaultValue: "Read-Only")
    }

    // MARK: - Battery Status

    public static func percentage(_ value: Int, _ m: LocalizationManager) -> String {
        m.format("battery.percentage_format", defaultValue: "%lld%%", Int64(value))
    }

    public static func acConnected(_ m: LocalizationManager) -> String {
        m.text("battery.ac_connected", defaultValue: "Power Adapter Connected")
    }

    public static func onBattery(_ m: LocalizationManager) -> String {
        m.text("battery.on_battery", defaultValue: "On Battery Power")
    }

    public static func batteryUnavailable(_ m: LocalizationManager) -> String {
        m.text("battery.unavailable", defaultValue: "Battery status unavailable")
    }

    public static func stateCharged(_ m: LocalizationManager) -> String {
        m.text("battery.state.charged", defaultValue: "Fully Charged")
    }

    public static func stateCharging(_ m: LocalizationManager) -> String {
        m.text("battery.state.charging", defaultValue: "Charging")
    }

    public static func stateDischarging(_ m: LocalizationManager) -> String {
        m.text("battery.state.discharging", defaultValue: "Using Battery")
    }

    public static func stateNotCharging(_ m: LocalizationManager) -> String {
        m.text("battery.state.not_charging", defaultValue: "Not Charging")
    }

    public static func statePausedAtLimit(_ m: LocalizationManager) -> String {
        m.text("battery.state.paused_at_limit", defaultValue: "Charging Paused at Limit")
    }

    // MARK: - Limits & Policy Source

    public static func requestedLimitLabel(_ m: LocalizationManager) -> String {
        m.text("limit.requested_label", defaultValue: "Requested Policy")
    }

    public static func appliedLimitLabel(_ m: LocalizationManager) -> String {
        m.text("limit.applied_label", defaultValue: "Confirmed Limit")
    }

    public static func applyingLimit(_ value: Int, _ m: LocalizationManager) -> String {
        m.format("limit.applying_format", defaultValue: "Applying %lld%%…", Int64(value))
    }

    public static func limitNotApplied(_ m: LocalizationManager) -> String {
        m.text("limit.not_applied", defaultValue: "Not Applied")
    }

    public static func policySource(_ source: PolicySource, _ m: LocalizationManager) -> String {
        switch source {
        case .boost: return m.text("policy.source.boost", defaultValue: "Boost")
        case .schedule: return m.text("policy.source.schedule", defaultValue: "Weekly Schedule")
        case .defaultLimit: return m.text("policy.source.default", defaultValue: "Default Limit")
        }
    }

    // MARK: - Charge Control & Boost

    public static func defaultLimitLabel(_ m: LocalizationManager) -> String {
        m.text("control.default_limit_label", defaultValue: "Default Charge Limit")
    }

    public static func snappedNotice(requested: Int, applied: Int, _ m: LocalizationManager) -> String {
        m.format("control.snapped_notice_format", defaultValue: "Hardware supports %2$lld%%; requested %1$lld%%.", Int64(requested), Int64(applied))
    }

    public static func boostStart(_ m: LocalizationManager) -> String {
        m.text("boost.button.start", defaultValue: "Boost to 100%")
    }

    public static func boostStarting(_ m: LocalizationManager) -> String {
        m.text("boost.button.starting", defaultValue: "Starting Boost…")
    }

    public static func boostCancel(_ m: LocalizationManager) -> String {
        m.text("boost.button.cancel", defaultValue: "Cancel Boost")
    }

    public static func boostActiveBanner(_ m: LocalizationManager) -> String {
        m.text("boost.active_banner", defaultValue: "Boost active — charging to 100%")
    }

    public static func boostDisabledFull(_ m: LocalizationManager) -> String {
        m.text("boost.disabled.already_full", defaultValue: "Battery is already at 100%.")
    }

    public static func boostDisabledReadOnly(_ m: LocalizationManager) -> String {
        m.text("boost.disabled.read_only", defaultValue: "Boost requires verified hardware charge control.")
    }

    // MARK: - Schedule

    public static func activeScheduleLabel(_ m: LocalizationManager) -> String {
        m.text("schedule.active_label", defaultValue: "Active Schedule")
    }

    public static func nextScheduleLabel(_ m: LocalizationManager) -> String {
        m.text("schedule.next_label", defaultValue: "Next Scheduled")
    }

    public static func noActiveSchedule(_ m: LocalizationManager) -> String {
        m.text("schedule.none_active", defaultValue: "Using default limit")
    }

    public static func noUpcomingSchedule(_ m: LocalizationManager) -> String {
        m.text("schedule.none_upcoming", defaultValue: "No upcoming rules")
    }

    public static func manageSchedules(_ m: LocalizationManager) -> String {
        m.text("schedule.manage_button", defaultValue: "Manage Schedules…")
    }

    public static func activeRuleSummary(_ occ: RuleOccurrence, _ m: LocalizationManager) -> String {
        let days = m.weekdayList(occ.rule.weekdays)
        let until = m.formatTimeOnly(occ.interval.end)
        return m.format("schedule.active_rule_format", defaultValue: "%1$@ → %2$lld%% (until %3$@)", days, Int64(occ.rule.targetLimit), until)
    }

    public static func nextRuleSummary(_ occ: RuleOccurrence, _ m: LocalizationManager) -> String {
        let start = m.formatWeekdayAndTime(occ.interval.start)
        return m.format("schedule.next_rule_format", defaultValue: "%1$@ → %2$lld%%", start, Int64(occ.rule.targetLimit))
    }

    public static func scheduleEmptyTitle(_ m: LocalizationManager) -> String {
        m.text("schedule.empty_title", defaultValue: "No Weekly Schedules")
    }

    public static func scheduleEmptySubtitle(_ m: LocalizationManager) -> String {
        m.text("schedule.empty_subtitle", defaultValue: "Create weekly rules to raise or lower your charge limit automatically at specific times.")
    }

    public static func scheduleAddRule(_ m: LocalizationManager) -> String {
        m.text("schedule.add_rule", defaultValue: "Add Rule")
    }

    public static func scheduleEdit(_ m: LocalizationManager) -> String {
        m.text("schedule.edit", defaultValue: "Edit")
    }

    public static func scheduleDelete(_ m: LocalizationManager) -> String {
        m.text("schedule.delete", defaultValue: "Delete")
    }

    public static func scheduleEnabled(_ m: LocalizationManager) -> String {
        m.text("schedule.enabled", defaultValue: "Enabled")
    }

    public static func scheduleWeekdays(_ m: LocalizationManager) -> String {
        m.text("schedule.weekdays", defaultValue: "Repeat On")
    }

    public static func scheduleStartTime(_ m: LocalizationManager) -> String {
        m.text("schedule.start_time", defaultValue: "Start Time")
    }

    public static func scheduleEndTime(_ m: LocalizationManager) -> String {
        m.text("schedule.end_time", defaultValue: "End Time")
    }

    public static func scheduleNextDayBadge(_ m: LocalizationManager) -> String {
        m.text("schedule.next_day_badge", defaultValue: "+1 day")
    }

    public static func scheduleTargetLimit(_ m: LocalizationManager) -> String {
        m.text("schedule.target_limit", defaultValue: "Target Limit")
    }

    public static func scheduleSave(_ m: LocalizationManager) -> String {
        m.text("schedule.save", defaultValue: "Save")
    }

    public static func scheduleCancel(_ m: LocalizationManager) -> String {
        m.text("schedule.cancel", defaultValue: "Cancel")
    }

    public static func scheduleEditorNewTitle(_ m: LocalizationManager) -> String {
        m.text("schedule.editor.title_new", defaultValue: "New Charging Rule")
    }

    public static func scheduleEditorEditTitle(_ m: LocalizationManager) -> String {
        m.text("schedule.editor.title_edit", defaultValue: "Edit Charging Rule")
    }

    public static func scheduleTimezoneNote(_ identifier: String, _ m: LocalizationManager) -> String {
        m.format("schedule.timezone_note_format", defaultValue: "Evaluated in system time zone: %@", identifier)
    }

    public static func scheduleIssue(_ issue: ScheduleValidationIssue, _ m: LocalizationManager) -> String {
        switch issue {
        case .noWeekdays:
            return m.text("schedule.error.no_weekdays", defaultValue: "Select at least one day of the week.")
        case .zeroDuration:
            return m.text("schedule.error.zero_duration", defaultValue: "Start and end times must be different.")
        case let .unsupportedLimit(limit):
            return m.format("schedule.error.unsupported_limit_format", defaultValue: "Target limit %lld%% must be between 50%% and 100%%.", Int64(limit))
        case .overlaps:
            return m.text("schedule.error.overlaps", defaultValue: "This rule overlaps with an existing enabled rule.")
        }
    }

    // MARK: - Settings

    public static func settingsWindowTitle(_ m: LocalizationManager) -> String {
        m.text("settings.window.title", defaultValue: "iBattery Settings")
    }

    public static func tabGeneral(_ m: LocalizationManager) -> String {
        m.text("settings.tab.general", defaultValue: "General")
    }

    public static func tabSchedule(_ m: LocalizationManager) -> String {
        m.text("settings.tab.schedule", defaultValue: "Schedule")
    }

    public static func tabLanguage(_ m: LocalizationManager) -> String {
        m.text("settings.tab.language", defaultValue: "Language")
    }

    public static func tabCompatibility(_ m: LocalizationManager) -> String {
        m.text("settings.tab.compatibility", defaultValue: "Compatibility")
    }

    public static func tabAbout(_ m: LocalizationManager) -> String {
        m.text("settings.tab.about", defaultValue: "About")
    }

    public static func launchAtLogin(_ m: LocalizationManager) -> String {
        m.text("settings.general.launch_at_login", defaultValue: "Launch iBattery at Login")
    }

    public static func hardwareControlToggle(_ m: LocalizationManager) -> String {
        m.text("settings.general.hardware_control_toggle", defaultValue: "Enable Hardware Charge Control")
    }

    public static func hardwareControlDescription(_ m: LocalizationManager) -> String {
        m.text("settings.general.hardware_control_description", defaultValue: "Allow iBattery's privileged helper to enforce charge limits on supported Apple Silicon hardware.")
    }

    public static func simulationToggle(_ m: LocalizationManager) -> String {
        m.text("settings.general.simulation_toggle", defaultValue: "Use Simulation Mode (No Hardware Writes)")
    }

    public static func simulationDescription(_ m: LocalizationManager) -> String {
        m.text("settings.general.simulation_description", defaultValue: "Preview policies, Boost, and schedules without touching real hardware. Clearly marked as Simulated.")
    }

    // MARK: - Helper & Language

    public static func helperEnable(_ m: LocalizationManager) -> String {
        m.text("helper.action.enable", defaultValue: "Install Helper")
    }

    public static func helperRemove(_ m: LocalizationManager) -> String {
        m.text("helper.action.remove", defaultValue: "Uninstall Helper")
    }

    public static func helperOpenLoginItems(_ m: LocalizationManager) -> String {
        m.text("helper.action.open_login_items", defaultValue: "Open Login Items…")
    }

    public static func helperStatusEnabled(_ m: LocalizationManager) -> String {
        m.text("helper.status.enabled", defaultValue: "Installed & Running")
    }

    public static func helperStatusNotRegistered(_ m: LocalizationManager) -> String {
        m.text("helper.status.not_registered", defaultValue: "Not Installed")
    }

    public static func helperStatusRequiresApproval(_ m: LocalizationManager) -> String {
        m.text("helper.status.requires_approval", defaultValue: "Approval Needed in System Settings")
    }

    public static func languagePickerLabel(_ m: LocalizationManager) -> String {
        m.text("language.picker_label", defaultValue: "Application Language")
    }

    public static func languageName(_ lang: AppLanguage, _ m: LocalizationManager) -> String {
        switch lang {
        case .system: return m.text("language.system_default", defaultValue: "System Default")
        case .english: return m.text("language.english", defaultValue: "English")
        case .korean: return m.text("language.korean", defaultValue: "한국어")
        case .japanese: return m.text("language.japanese", defaultValue: "日本語")
        }
    }

    public static func languageRestartNote(_ m: LocalizationManager) -> String {
        m.text("language.restart_note", defaultValue: "All iBattery views update immediately. Standard macOS window buttons or system-provided dialogs may require reopening the window or restarting the app.")
    }

    // MARK: - Compatibility & Unsupported Reasons

    public static func compatibilityModel(_ m: LocalizationManager) -> String {
        m.text("compatibility.model", defaultValue: "Mac Model")
    }

    public static func compatibilityArchitecture(_ m: LocalizationManager) -> String {
        m.text("compatibility.architecture", defaultValue: "Architecture")
    }

    public static func compatibilityMacOSVersion(_ m: LocalizationManager) -> String {
        m.text("compatibility.macos_version", defaultValue: "macOS Version")
    }

    public static func compatibilityCodeSigning(_ m: LocalizationManager) -> String {
        m.text("compatibility.code_signing", defaultValue: "Code Signature")
    }

    public static func compatibilitySigningAdHoc(_ m: LocalizationManager) -> String {
        m.text("compatibility.signing_ad_hoc", defaultValue: "Unsigned / Ad-hoc Build")
    }

    public static func compatibilitySigningTeam(_ teamID: String, _ m: LocalizationManager) -> String {
        m.format("compatibility.signing_team_format", defaultValue: "Signed (Team %@)", teamID)
    }

    public static func compatibilityHelperStatus(_ m: LocalizationManager) -> String {
        m.text("compatibility.helper_status", defaultValue: "Privileged Helper")
    }

    public static func compatibilityControlMode(_ m: LocalizationManager) -> String {
        m.text("compatibility.control_mode", defaultValue: "Control Mode")
    }

    public static func compatibilityModeReadWrite(_ m: LocalizationManager) -> String {
        m.text("compatibility.mode_read_write", defaultValue: "Verified Hardware Control")
    }

    public static func compatibilityModeReadOnly(_ m: LocalizationManager) -> String {
        m.text("compatibility.mode_read_only", defaultValue: "Read-Only")
    }

    public static func compatibilityBackend(_ m: LocalizationManager) -> String {
        m.text("compatibility.backend", defaultValue: "Active Backend")
    }

    public static func compatibilitySupportedLimits(_ m: LocalizationManager) -> String {
        m.text("compatibility.supported_limits", defaultValue: "Supported Limits")
    }

    public static func compatibilitySupportedLimitsNone(_ m: LocalizationManager) -> String {
        m.text("compatibility.supported_limits_none", defaultValue: "None (Read-Only)")
    }

    public static func compatibilityMacOSNote(_ m: LocalizationManager) -> String {
        m.text("compatibility.macos_note", defaultValue: "On macOS 26.4 and later, Apple's built-in Battery Charge Limit (80–100%) runs independently. When iBattery's hardware control is off or in read-only mode, macOS continues managing charging normally.")
    }

    public static func compatibilityRefresh(_ m: LocalizationManager) -> String {
        m.text("compatibility.refresh", defaultValue: "Re-check Compatibility")
    }

    public static func unsupportedMessage(_ reason: UnsupportedReason, _ m: LocalizationManager) -> String {
        switch reason {
        case .noBattery:
            return m.text("unsupported.no_battery", defaultValue: "No internal battery was detected on this Mac.")
        case .notAppleSilicon:
            return m.text("unsupported.not_apple_silicon", defaultValue: "Hardware charge control supports Apple Silicon MacBooks. This Mac runs in read-only mode.")
        case .unsupportedFirmware:
            return m.text("unsupported.unsupported_firmware", defaultValue: "No verified SMC charge-control interface was found on this firmware. Running in read-only mode.")
        case .controlRejected:
            return m.text("unsupported.control_rejected", defaultValue: "This firmware restricts direct SMC charge-control writes. iBattery switched to read-only mode for safety.")
        case .controlDisabled:
            return m.text("unsupported.control_disabled", defaultValue: "Hardware charge control is turned off in Settings. iBattery is monitoring your battery in read-only mode.")
        case .helperUnavailable:
            return m.text("unsupported.helper_unavailable", defaultValue: "The privileged helper is not installed. Install it in Settings to apply charge limits on hardware.")
        case .helperRequiresApproval:
            return m.text("unsupported.helper_requires_approval", defaultValue: "Approve iBattery's background helper in System Settings › General › Login Items to enable hardware charge control.")
        case .unsignedBuild:
            return m.text("unsupported.unsigned_build", defaultValue: "This build has no Apple Developer team signature, so the privileged helper cannot verify the caller. Running in read-only mode.")
        }
    }

    // MARK: - Hardware Errors & Notifications

    public static func hardwareError(_ error: HardwareError, _ m: LocalizationManager) -> String {
        switch error {
        case let .unsupported(reason):
            return unsupportedMessage(reason, m)
        case .batteryUnavailable:
            return m.text("error.hardware.battery_unavailable", defaultValue: "Battery telemetry could not be read.")
        case .helperUnavailable:
            return m.text("error.hardware.helper_unavailable", defaultValue: "Could not connect to the privileged helper.")
        case let .writeFailed(code):
            return m.format("error.hardware.write_failed_format", defaultValue: "Hardware write failed (code %d).", code)
        case let .readFailed(code):
            return m.format("error.hardware.read_failed_format", defaultValue: "Hardware read failed (code %d).", code)
        case .verificationFailed:
            return m.text("error.hardware.verification_failed", defaultValue: "Hardware did not confirm the requested charge state.")
        case let .invalidLimit(limit):
            return m.format("error.hardware.invalid_limit_format", defaultValue: "Charge limit %lld%% is outside the supported range.", Int64(limit))
        case .timeout:
            return m.text("error.hardware.timeout", defaultValue: "The hardware controller timed out.")
        }
    }

    public static func retry(_ m: LocalizationManager) -> String {
        m.text("error.hardware.retry", defaultValue: "Retry")
    }

    public static func notificationBoostCompletedTitle(_ m: LocalizationManager) -> String {
        m.text("notification.boost_completed.title", defaultValue: "Boost Complete")
    }

    public static func notificationBoostCompletedBody(_ restoredLimit: Int, _ m: LocalizationManager) -> String {
        m.format("notification.boost_completed.body_format", defaultValue: "Battery reached 100%. Restored your %lld%% limit.", Int64(restoredLimit))
    }

    public static func notificationBoostFailedTitle(_ m: LocalizationManager) -> String {
        m.text("notification.boost_failed.title", defaultValue: "Could Not Start Boost")
    }

    public static func notificationHardwareFailedTitle(_ m: LocalizationManager) -> String {
        m.text("notification.hardware_failed.title", defaultValue: "Charge Control Error")
    }

    // MARK: - About

    public static func aboutTagline(_ m: LocalizationManager) -> String {
        m.text("about.tagline", defaultValue: "Smarter charging. Beautifully simple.")
    }

    public static func aboutVersion(version: String, build: String, _ m: LocalizationManager) -> String {
        m.format("about.version_format", defaultValue: "Version %1$@ (%2$@)", version, build)
    }

    public static func aboutLicense(_ m: LocalizationManager) -> String {
        m.text("about.license", defaultValue: "License: GPL-3.0-only")
    }

    public static func aboutCopyright(_ m: LocalizationManager) -> String {
        m.text("about.copyright", defaultValue: "Open-source software licensed under GPL-3.0-only.")
    }

    public static func aboutPrivacy(_ m: LocalizationManager) -> String {
        m.text("about.privacy", defaultValue: "iBattery operates strictly offline. No telemetry, analytics, or network connections are ever used.")
    }

    public static func aboutRepository(_ m: LocalizationManager) -> String {
        m.text("about.repository", defaultValue: "GitHub Repository")
    }

    // MARK: - Accessibility

    public static func accessibilityMenuBarStatus(_ percentage: Int, _ m: LocalizationManager) -> String {
        m.format("accessibility.menubar_status", defaultValue: "iBattery, battery %lld percent", Int64(percentage))
    }

    public static func accessibilityMenuBarUnknown(_ m: LocalizationManager) -> String {
        m.text("accessibility.menubar_unknown", defaultValue: "iBattery, battery status unavailable")
    }

    public static func accessibilitySettingsButton(_ m: LocalizationManager) -> String {
        m.text("accessibility.settings_button", defaultValue: "Open iBattery Settings")
    }

    public static func accessibilityQuitButton(_ m: LocalizationManager) -> String {
        m.text("accessibility.quit_button", defaultValue: "Quit iBattery")
    }

    public static func accessibilityLimitSlider(_ m: LocalizationManager) -> String {
        m.text("accessibility.limit_slider", defaultValue: "Default battery charge limit")
    }

    public static func accessibilityBoostHint(_ m: LocalizationManager) -> String {
        m.text("accessibility.boost_button", defaultValue: "Temporarily charge the battery to 100%, then restore your previous limit")
    }
}
