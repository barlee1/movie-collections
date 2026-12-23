//
//  CollectionExporter.swift
//  MovieCollection
//
//  Purpose: Writes the shelf to a CSV file for backup or use in a spreadsheet.
//  The columns match what the spreadsheet importer reads (plus the user's
//  stars and review), so an exported shelf can be imported again.
//  Used in: SettingsView (Data › Export).
//

import Foundation

enum CollectionExporter {

    static let columns = [
        "Title", "Year", "Type", "Format", "Service", "Where", "Rating", "Watched", "Times Watched",
        "My Rating", "Review", "Tags", "Director", "Cast", "Genres", "Notes", "Owned Seasons", "Seasons Watched", "Edition",
    ]

    /// The shelf as CSV text, in A to Z order, with a column for each custom
    /// field. A title with several copies gets one row per copy (the title's
    /// details repeated), which the importer reads back as copies.
    static func csv(for titles: [OwnedTitle], customFields: [CustomField] = []) -> String {
        let header = columns + customFields.map(\.name)
        let rows = ShelfViewModel.sorted(titles, by: .aToZ).flatMap { title in
            let copies: [any CopyDetails] = title.allCopies.isEmpty ? [title] : title.allCopies
            return copies.map { copy in
                row(for: title, copy: copy) + customFields.map { field in
                    let values = (copy as? TitleCopy)?.customValues ?? title.customValues
                    return values.first { $0.field?.id == field.id }?.csvText ?? ""
                }
            }
        }
        return ([header] + rows).map { $0.map(escape).joined(separator: ",") }.joined(separator: "\n") + "\n"
    }

    /// One title's fields, in the same order as `columns`.
    private static func row(for title: OwnedTitle, copy: any CopyDetails) -> [String] {
        // As entered: "2019-03-04", "2019-03", "2019", or "yes" when the date is unknown.
        let watched: String =
            if let watch = title.lastDatedWatch {
                partialDateText(watch)
            } else if let date = title.lastWatched {
                dateText(date)
            } else {
                title.isWatched ? "yes" : ""
            }
        let timesWatched: String = title.watchCount == 0 ? "" : String(title.watchCount)
        let myRating: String = title.review.map { $0.rating.starText } ?? ""
        let tags: String = title.sortedTags.map(\.name).joined(separator: ", ")
        var fields: [String] = [title.title, title.year.map(String.init) ?? "", title.kind.rawValue, copy.formatName]
        fields += [copy.service?.rawValue ?? "", copy.storageLocation?.name ?? "", title.filmRating?.rawValue ?? ""]
        fields += [watched, timesWatched, myRating, title.review?.text ?? "", tags]
        fields += [title.director, title.cast.joined(separator: ", "), title.genres.joined(separator: ", "), title.notes]
        // Shows only: "1-5" and "1-3, 5".
        fields += [
            ImportParsing.seasonsText(copy.ownedSeasons),
            ImportParsing.seasonsText(Array(title.seasonWatchCounts.keys)),
            copy.edition,
        ]
        return fields
    }

    /// Writes the CSV to a temporary file named for sharing, e.g. "Movie Library Shelf 2026-10-27.csv".
    static func exportFile(for titles: [OwnedTitle], customFields: [CustomField] = []) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "Movie Library Shelf \(dateText(.now)).csv")
        try csv(for: titles, customFields: customFields).write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    // MARK: - Helpers

    /// Quotes a field when it has a comma, quote, or line break, doubling any quotes.
    nonisolated static func escape(_ field: String) -> String {
        guard field.contains(where: { $0 == "," || $0 == "\"" || $0.isNewline }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// A watch's date as precise as it's known, which the importer reads back.
    private static func partialDateText(_ watch: WatchEvent) -> String {
        switch watch.datePrecision {
        case .year: watch.date.formatted(.iso8601.year())
        case .month: watch.date.formatted(.iso8601.year().month())
        case .day, .unknown: dateText(watch.date)
        }
    }

    /// Dates as yyyy-MM-dd, which the importer reads back.
    private nonisolated static func dateText(_ date: Date) -> String {
        date.formatted(.iso8601.year().month().day())
    }
}
