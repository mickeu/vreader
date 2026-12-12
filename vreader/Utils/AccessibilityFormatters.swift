// Purpose: VoiceOver-friendly text formatting for accessibility labels.
// Expands abbreviated display strings into full words spoken clearly by VoiceOver.
//
// Key decisions:
// - Mirrors ReadingTimeFormatter but produces expanded strings.
// - Singular/plural handled for hours, minutes, pages.
// - Does not duplicate display logic — only adds accessible alternatives.
// - All methods are pure functions with no side effects.
//
// @coordinates-with: ReadingTimeFormatter.swift, BookCardView.swift, BookRowView.swift,
//   FileAvailabilityBadge.swift, SyncStatusView.swift

import Foundation

/// Formatting utilities for VoiceOver-accessible labels.
enum AccessibilityFormatters {

    // MARK: - Reading Time

    /// Formats total reading seconds into VoiceOver-friendly text.
    /// Returns nil for zero or negative values.
    ///
    /// Examples:
    /// - 0 -> nil
    /// - 30 -> "less than 1 minute read"
    /// - 120 -> "2 minutes read"
    /// - 5400 -> "1 hour 30 minutes read"
    static func accessibleReadingTime(totalSeconds: Int) -> String? {
        guard totalSeconds > 0 else { return nil }

        let totalMinutes = totalSeconds / 60

        if totalMinutes < 1 {
            return L10n.text("accessibilityformatters.reading.less.than.one.minute")
        }

        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60

        if hours == 0 {
            return String(format: L10n.text("accessibilityformatters.reading.minutes", comment: ""), minutes)
        }

        if minutes == 0 {
            return String(format: L10n.text("accessibilityformatters.reading.hours", comment: ""), hours)
        }

        return String(format: L10n.text("accessibilityformatters.reading.hours.minutes", comment: ""), hours, minutes)
    }

    // MARK: - Speed

    // MARK: - Format Badge

    /// Returns an accessible format description (e.g., "EPUB format").
    static func accessibleFormatBadge(format: String) -> String {
        let badge = ReadingTimeFormatter.formatBadgeLabel(format: format)
        if badge.isEmpty {
            return L10n.text("accessibilityformatters.swift.unknown.format")
        }
        return String(format: L10n.text("accessibilityformatters.format", comment: ""), badge)
    }

    // MARK: - Book Description

    /// Constructs a complete VoiceOver description for a book item.
    static func accessibleBookDescription(
        title: String,
        author: String?,
        format: String,
        readingTimeSeconds: Int
    ) -> String {
        var parts: [String] = [title]

        if let author, !author.isEmpty {
            parts.append(String(format: L10n.text("accessibilityformatters.author", comment: ""), author))
        }

        parts.append(accessibleFormatBadge(format: format))

        if let time = accessibleReadingTime(totalSeconds: readingTimeSeconds) {
            parts.append(time)
        }

        return parts.joined(separator: ", ")
    }

    // MARK: - Page Indicator

    // MARK: - File Availability

    /// Returns a VoiceOver-friendly description of file download state.
    static func accessibleFileAvailability(state: FileAvailability) -> String {
        switch state {
        case .metadataOnly: return L10n.text("accessibilityformatters.swift.available.for.download")
        case .queuedDownload: return L10n.text("accessibilityformatters.swift.download.queued")
        case .downloading: return L10n.text("accessibilityformatters.swift.downloading")
        case .available: return L10n.text("backup.downloaded")
        case .failed: return L10n.text("backup.download.failed")
        case .stale: return L10n.text("accessibilityformatters.swift.update.available")
        }
    }

    // MARK: - Sync Status

    /// Returns a VoiceOver-friendly description of sync state.
    static func accessibleSyncStatus(_ status: SyncStatus) -> String {
        switch status {
        case .disabled: return L10n.text("accessibilityformatters.swift.sync.disabled")
        case .idle: return L10n.text("accessibilityformatters.swift.synced")
        case .syncing: return L10n.text("accessibilityformatters.swift.syncing.in.progress")
        case .error: return L10n.text("accessibilityformatters.swift.sync.error")
        case .offline: return L10n.text("accessibilityformatters.swift.offline")
        }
    }
}
