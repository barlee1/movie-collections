//
//  TitleCopy.swift
//  MovieCollection
//
//  Purpose: Another copy of a title the user already has, like the digital
//  copy that came with a DVD, a second DVD, or Seasons 4–5 of a show whose
//  first seasons are on disc. A title's first copy lives in the title's own
//  fields (format, service, location, loan, custom values), so data from
//  before version 9 needed no changes; `TitleCopy` holds every copy after
//  that. `CopyDetails` lets both be handled the same way.
//  Used in: OwnedTitle (`extraCopies`), the detail screen's Copies box, the
//  duplicate prompt, loans, locations, and the shelf's format filters.
//  Part of SchemaV9 (see SchemaVersions.swift); the app uses the TitleCopy typealias.
//

import Foundation
import SwiftData

extension SchemaV9 {
    @Model
    final class TitleCopy {
        var id: UUID = UUID()
        var format: MediaFormat = MediaFormat.dvd
        /// Which kind of disc, for a physical copy. Use `physicalMedia`.
        var physicalMediaName: String = "DVD"
        /// Where a digital or streaming copy lives.
        var service: StreamingService?
        /// An optional name like "Director's Cut", "Criterion", or "Steelbook".
        var edition: String = ""
        /// For TV shows, the seasons this copy covers, e.g. [4, 5].
        var ownedSeasons: [Int] = []
        var dateAdded: Date = Date.now

        /// Where a physical copy is kept. Nil for digital and streaming copies.
        var storageLocation: StorageLocation?
        var loanedTo: String?
        var loanedOn: Date?
        var locationBeforeLoanID: UUID?
        var loanDueOn: Date?

        var ownedTitle: OwnedTitle?

        /// This copy's values for the user's custom fields (Steelbook, Region, Signed).
        @Relationship(deleteRule: .cascade, inverse: \CustomFieldValue.copy)
        var storedCustomValues: [CustomFieldValue]? = []
        /// `storedCustomValues`, never nil. (iCloud sync needs the stored relationship to be optional.)
        var customValues: [CustomFieldValue] {
            get { storedCustomValues ?? [] }
            set { storedCustomValues = newValue }
        }

        init(
            format: MediaFormat,
            physicalMedia: PhysicalMedia = .dvd,
            service: StreamingService? = nil,
            edition: String = "",
            ownedSeasons: [Int] = [],
            dateAdded: Date = .now
        ) {
            self.id = UUID()
            self.format = format
            self.physicalMediaName = physicalMedia.rawValue
            self.service = format.needsService ? service : nil
            self.edition = edition
            self.ownedSeasons = ownedSeasons
            self.dateAdded = dateAdded
        }
    }
}

// MARK: - Shared copy details

/// One copy of a title: the title itself (its first copy) or a `TitleCopy`.
/// Everything about how and where a copy is kept reads the same for both.
protocol CopyDetails: AnyObject {
    var format: MediaFormat { get set }
    var physicalMediaName: String { get set }
    var service: StreamingService? { get set }
    var edition: String { get set }
    var ownedSeasons: [Int] { get set }
    var storageLocation: StorageLocation? { get set }
    var loanedTo: String? { get set }
    var loanedOn: Date? { get set }
    var locationBeforeLoanID: UUID? { get set }
    var loanDueOn: Date? { get set }
}

extension SchemaV9.OwnedTitle: CopyDetails {}
extension SchemaV9.TitleCopy: CopyDetails {}

extension CopyDetails {
    /// Which kind of physical copy it is. Only used when `format` is physical.
    var physicalMedia: PhysicalMedia {
        get { PhysicalMedia(rawValue: physicalMediaName) ?? .dvd }
        set { physicalMediaName = newValue.rawValue }
    }

    /// What the user calls this copy: "Blu-ray" or "VHS" for a physical
    /// copy, otherwise "Digital" or "Streaming".
    var formatName: String { format.isPhysical ? physicalMedia.rawValue : format.rawValue }

    /// The location tag, e.g. "Owned · Blu-ray" or "Streaming".
    var locationLabel: String { format.isOwned ? "Owned · \(formatName)" : formatName }

    var formatSystemImage: String { format.isPhysical ? physicalMedia.systemImage : format.systemImage }

    var isLoanedOut: Bool { storageLocation?.role == .loanedOut }

    /// Loaned out and past its due-back day.
    var isLoanOverdue: Bool {
        guard isLoanedOut, let loanDueOn else { return false }
        return Calendar.current.startOfDay(for: loanDueOn) < Calendar.current.startOfDay(for: .now)
    }

    /// "Blu-ray · Director's Cut", or just "Blu-ray" with no edition.
    var copyName: String {
        let edition = edition.trimmingCharacters(in: .whitespaces)
        return edition.isEmpty ? formatName : "\(formatName) · \(edition)"
    }

    /// How good a copy is, for picking the one to show on the shelf card:
    /// 4K, then Blu-ray, DVD, VHS, Other, Digital, Streaming.
    var qualityRank: Int {
        switch format {
        case .dvd:
            switch physicalMedia {
            case .uhd4K: 0
            case .bluRay: 1
            case .dvd: 2
            case .vhs: 3
            case .other: 4
            }
        case .digital: 5
        case .streaming: 6
        }
    }
}

// MARK: - Every copy of a title

extension SchemaV9.OwnedTitle {
    /// Every copy: the title's own first copy, then extra copies oldest first.
    /// Empty for titles that aren't on the shelf.
    var allCopies: [any CopyDetails] {
        guard isOnShelf else { return [] }
        return [self] + extraCopies.sorted { $0.dateAdded < $1.dateAdded }
    }

    var copyCount: Int { allCopies.count }
    var hasSeveralCopies: Bool { copyCount > 1 }

    /// The best copy (4K before Blu-ray before DVD … before streaming), for the shelf badge.
    var bestCopy: any CopyDetails {
        allCopies.min { $0.qualityRank < $1.qualityRank } ?? self
    }

    /// "DVD + Digital", "2 × DVD", or "Blu-ray + 4K + Digital", best first.
    /// Just the format name ("Blu-ray") for a single copy.
    var copySummary: String {
        let copies = allCopies
        guard copies.count > 1 else { return formatName }
        var order: [String] = []
        var counts: [String: (count: Int, rank: Int)] = [:]
        for copy in copies {
            let name = copy.formatName
            if let existing = counts[name] {
                counts[name] = (existing.count + 1, min(existing.rank, copy.qualityRank))
            } else {
                counts[name] = (1, copy.qualityRank)
                order.append(name)
            }
        }
        return order
            .sorted { (counts[$0]?.rank ?? 0) < (counts[$1]?.rank ?? 0) }
            .map { name in
                let count = counts[name]?.count ?? 1
                return count > 1 ? "\(count) × \(name)" : name
            }
            .joined(separator: " + ")
    }

    /// Whether any copy is in this format (for shelf and Tonight filters).
    func hasCopy(in format: MediaFormat) -> Bool {
        allCopies.contains { $0.format == format }
    }

    /// Whether any copy is loaned out.
    var hasLoanedCopy: Bool { allCopies.contains { $0.isLoanedOut } }

    /// When the longest-out loaned copy went out.
    var oldestLoan: Date? { allCopies.filter(\.isLoanedOut).compactMap(\.loanedOn).min() }

    /// The copies that are loaned out.
    var loanedCopies: [any CopyDetails] { allCopies.filter(\.isLoanedOut) }

    /// "Seasons 1–3 on DVD, 4–5 on Digital" when copies split a show's
    /// seasons, or the one copy's label. Nil when no seasons are recorded.
    var ownedSeasonsSummary: String? {
        let withSeasons = allCopies.filter { !$0.ownedSeasons.isEmpty }
        guard !withSeasons.isEmpty else { return nil }
        let all = Set(withSeasons.flatMap(\.ownedSeasons))
        let total = OwnedTitle.seasonsLabel(Array(all), allSeasons: seasonNumbers) ?? ""
        guard withSeasons.count > 1 else { return total }
        let parts = withSeasons.map { copy in
            "\(ImportParsing.seasonsText(copy.ownedSeasons).replacingOccurrences(of: "-", with: "–")) \(copy.formatName)"
        }
        return "\(total) (\(parts.joined(separator: ", ")))"
    }
}
