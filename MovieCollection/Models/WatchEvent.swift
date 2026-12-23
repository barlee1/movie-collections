//
//  WatchEvent.swift
//  MovieCollection
//
//  Purpose: One time a title was watched: its date and an optional note.
//  A title's watches make up its watch history ("1st watch", "2nd watch").
//  A watch also records which family members were there, and whether the
//  user was (a family member can watch something without them).
//  Used in: OwnedTitle, CollectionStore, the detail screen's watch history.
//  Part of SchemaV9 (see SchemaVersions.swift); the app uses the WatchEvent typealias.
//

import Foundation
import SwiftData

extension SchemaV9 {
    @Model
    final class WatchEvent {
        var date: Date = Date.now
        var note: String = ""
        var ownedTitle: OwnedTitle?
        /// Family members who were there (the inverse lives on FamilyMember).
        var storedViewers: [FamilyMember]? = []
        /// `storedViewers`, never nil. (iCloud sync needs the stored relationship to be optional.)
        var viewers: [FamilyMember] {
            get { storedViewers ?? [] }
            set { storedViewers = newValue }
        }
        /// False for a watch only family members were at, logged from their row
        /// on the detail screen. It doesn't count toward the user's own watches.
        /// Added in version 6; older watches default to true.
        var includesYou: Bool = true

        // MARK: Round 4 (version 9)

        /// How much of `date` is known (a `WatchDatePrecision` raw value). Use
        /// `datePrecision`. Saved as text because rows from before version 9
        /// have no stored value, and a missing enum can't be read back.
        var datePrecisionName: String = WatchDatePrecision.day.rawValue
        /// The TV season this watch was of, or nil for a movie or the whole show.
        var season: Int?

        init(date: Date, note: String = "", includesYou: Bool = true) {
            self.date = date
            self.note = note
            self.includesYou = includesYou
        }
    }
}

/// How much of a watch's date is known. People often mark films they saw
/// years ago, so a watch can have no date, just a year, a month, or a day.
nonisolated enum WatchDatePrecision: String, Codable, CaseIterable, Identifiable, Sendable {
    case unknown
    case year
    case month
    case day

    var id: String { rawValue }

    /// The choice in the "When did you watch it?" sheet.
    var choiceLabel: String {
        switch self {
        case .unknown: "Don't know"
        case .year: "Year"
        case .month: "Month and year"
        case .day: "Exact date"
        }
    }

    /// The date trimmed to what's known: Jan 1 of the year, the 1st of the
    /// month, or the start of the day. Unknown keeps the date as given
    /// (the moment it was logged), which only orders it among other watches.
    func normalized(_ date: Date, calendar: Calendar = .current) -> Date {
        let parts: Set<Calendar.Component> =
            switch self {
            case .unknown: []
            case .year: [.year]
            case .month: [.year, .month]
            case .day: [.year, .month, .day]
            }
        guard !parts.isEmpty else { return date }
        return calendar.date(from: calendar.dateComponents(parts, from: date)) ?? date
    }

    /// "Date unknown", "2019", "Mar 2019", or "Mar 4, 2019".
    func text(for date: Date) -> String {
        switch self {
        case .unknown: "Date unknown"
        case .year: date.formatted(.dateTime.year())
        case .month: date.formatted(.dateTime.month(.abbreviated).year())
        case .day: date.formatted(.dateTime.month(.abbreviated).day().year())
        }
    }
}

extension SchemaV9.WatchEvent {
    /// How much of `date` is known. Watches marked from a single tap start
    /// as `.unknown`; watches from before version 9 are full dates.
    var datePrecision: WatchDatePrecision {
        get { WatchDatePrecision(rawValue: datePrecisionName) ?? .day }
        set { datePrecisionName = newValue.rawValue }
    }

    var isDateKnown: Bool { datePrecision != .unknown }

    /// "Date unknown", "2019", "Mar 2019", or "Mar 4, 2019".
    var dateText: String { datePrecision.text(for: date) }

    /// Newest first, with unknown dates after every known one (and among
    /// themselves, most recently logged first).
    static func newestFirst(_ first: SchemaV9.WatchEvent, _ second: SchemaV9.WatchEvent) -> Bool {
        if first.isDateKnown != second.isDateKnown { return first.isDateKnown }
        return first.date > second.date
    }

    /// Changes when it was watched, trimming the date to what's known.
    func setDate(_ newDate: Date, precision: WatchDatePrecision) {
        datePrecision = precision
        date = precision.normalized(newDate)
    }
}

/// Labels for a title's watch history.
nonisolated enum WatchHistoryText {
    /// "1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "22nd", and so on.
    static func ordinal(_ number: Int) -> String {
        let lastTwo = number % 100
        let suffix =
            if (11...13).contains(lastTwo) {
                "th"
            } else {
                switch number % 10 {
                case 1: "st"
                case 2: "nd"
                case 3: "rd"
                default: "th"
                }
            }
        return "\(number)\(suffix)"
    }

    /// e.g. "Watched once" or "Watched 3 times"
    static func count(_ watches: Int) -> String {
        switch watches {
        case 0: "Not watched yet"
        case 1: "Watched once"
        case 2: "Watched twice"
        default: "Watched \(watches) times"
        }
    }
}
