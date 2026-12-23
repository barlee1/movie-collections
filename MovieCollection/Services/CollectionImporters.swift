//
//  CollectionImporters.swift
//  MovieCollection
//
//  Purpose: Reads collection spreadsheets and Letterboxd exports into rows the
//  import screens can preview before anything is saved.
//  Used in: SpreadsheetImportViewModel, LetterboxdImportViewModel.
//

import Foundation

// MARK: - Shared parsing helpers

nonisolated enum ImportParsing {
    /// Season numbers from a cell like "1-3, 5" or "Seasons 1–5". Text that
    /// isn't a number or a range is ignored.
    static func seasons(_ text: String?) -> [Int] {
        guard let text else { return [] }
        var seasons: Set<Int> = []
        let pattern = #"(\d+)\s*(?:-|–|—|to)\s*(\d+)|(\d+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            func number(_ index: Int) -> Int? {
                Range(match.range(at: index), in: text).flatMap { Int(text[$0]) }
            }
            if let first = number(1), let last = number(2), first <= last, last - first < 100 {
                seasons.formUnion(first...last)
            } else if let single = number(3) {
                seasons.insert(single)
            }
        }
        return seasons.sorted()
    }

    /// The other way: [1, 2, 3, 5] → "1-3, 5".
    static func seasonsText(_ seasons: [Int]) -> String {
        var runs: [(Int, Int)] = []
        for number in Set(seasons).sorted() {
            if let last = runs.last, last.1 + 1 == number {
                runs[runs.count - 1].1 = number
            } else {
                runs.append((number, number))
            }
        }
        return runs.map { $0.0 == $0.1 ? "\($0.0)" : "\($0.0)-\($0.1)" }.joined(separator: ", ")
    }


    /// Finds a column by any of its accepted header names (case-insensitive).
    static func value(_ record: [String: String], _ names: [String]) -> String? {
        for (header, value) in record where names.contains(header.trimmed.lowercased()) {
            let trimmed = value.trimmed
            if !trimmed.isEmpty { return trimmed }
        }
        return nil
    }

    /// Dates as spreadsheets and Letterboxd write them.
    /// A full date, a month ("2019-03", "Mar 2019"), or a year ("2019").
    static func partialDate(_ text: String) -> (date: Date, precision: WatchDatePrecision)? {
        if let day = date(text) { return (day, .day) }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for format in ["yyyy-MM", "MMM yyyy", "MMMM yyyy", "M/yyyy"] {
            formatter.dateFormat = format
            if let month = formatter.date(from: text) { return (WatchDatePrecision.month.normalized(month), .month) }
        }
        if text.count == 4, let year = Int(text), (1900...Calendar.current.component(.year, from: .now)).contains(year),
            let start = Calendar.current.date(from: DateComponents(year: year, month: 1, day: 1))
        {
            return (start, .year)
        }
        return nil
    }

    static func date(_ text: String?) -> Date? {
        guard let text, !text.isEmpty else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for format in ["yyyy-MM-dd", "M/d/yyyy", "M/d/yy", "MMM d, yyyy", "MMMM d, yyyy"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: text) { return date }
        }
        return nil
    }

    /// Service names as people tend to type them ("Prime", "HBO Max", "Disney Plus").
    static func service(_ text: String?) -> StreamingService? {
        guard let text else { return nil }
        let key = TitleMatcher.normalize(text)
        let aliases: [String: StreamingService] = [
            "plex": .plex,
            "amazon": .amazonPrime, "prime": .amazonPrime, "prime video": .amazonPrime,
            "amazon prime": .amazonPrime, "amazon prime video": .amazonPrime,
            "netflix": .netflix, "hulu": .hulu,
            "max": .max, "hbo max": .max, "hbo": .max,
            "disney": .disneyPlus, "disney plus": .disneyPlus,
            "apple tv": .appleTV, "apple tv plus": .appleTV, "itunes": .appleTV,
            "paramount": .paramountPlus, "paramount plus": .paramountPlus,
            "peacock": .peacock, "movies anywhere": .moviesAnywhere,
            "fandango at home": .fandangoAtHome, "vudu": .fandangoAtHome,
            "youtube": .youTube,
        ]
        // "Disney+" and "Apple TV+" normalize without the plus sign.
        return aliases[key] ?? StreamingService.allCases.first { TitleMatcher.normalize($0.rawValue) == key }
    }

    /// "DVD", "Blu-ray", "Digital", "Streaming", and similar.
    static func format(_ text: String?) -> MediaFormat? {
        guard let text else { return nil }
        let key = TitleMatcher.normalize(text)
        if PhysicalMedia.parse(text) != nil { return .dvd }
        if ["digital", "download", "owned digital"].contains(key) { return .digital }
        if ["streaming", "stream", "subscription"].contains(key) { return .streaming }
        return nil
    }
}

// MARK: - Spreadsheet import

/// One spreadsheet row, ready to preview and add.
nonisolated struct ImportedTitle: Identifiable, Hashable, Sendable {
    let id = UUID()
    var title: String
    var year: Int?
    var kind: TitleKind
    var format: MediaFormat
    var service: StreamingService?
    var filmRating: FilmRating?
    var lastWatched: Date?
    /// How much of `lastWatched` the sheet gave: "2019" is a year, "2019-03"
    /// a month, and "yes" or "x" an unknown date.
    var watchedPrecision: WatchDatePrecision = .day
    /// Where a disc is, by location name (e.g. "Shelf" or "Basement"). New names become new locations.
    var locationName: String?
    /// Tag names; new ones become new tags.
    var tagNames: [String] = []
    /// DVD, Blu-ray, VHS, or Other, for a physical copy.
    var physicalMedia: PhysicalMedia = .dvd
    /// The user's own notes about the title.
    var notes: String = ""
    /// "Director's Cut", "Criterion", or "Steelbook", for this copy.
    var edition: String = ""
    /// For a show: the seasons owned, and the seasons watched.
    var ownedSeasons: [Int] = []
    var watchedSeasons: [Int] = []
    /// The catalog movie this row matched, used to fill in director, cast, and genres.
    var catalogMatch: Movie?
    /// Already on the user's shelf, so it's unchecked by default.
    var isAlreadyOnShelf: Bool
    /// Cells from columns the importer doesn't know, by header (e.g. "Region": "A").
    /// Ones that match a custom field's name fill in that field.
    var otherCells: [String: String] = [:]
}

nonisolated enum SpreadsheetImporter {

    /// The columns the importer understands, shown on the import screen.
    static let supportedColumns = [
        ("Title", "Required"),
        ("Year", "e.g. 2006"),
        ("Format", "DVD, Blu-ray, VHS, Digital, or Streaming"),
        ("Service", "e.g. Netflix, Plex"),
        ("Rating", "e.g. PG-13"),
        ("Watched", "A date like 2024-09-25"),
        ("Type", "Movie or TV Show"),
        ("Where", "For discs, e.g. Shelf"),
        ("Tags", "Separated by commas"),
        ("Notes", "Your own notes"),
        ("Edition", "Like Director's Cut or Steelbook. Two rows for one title become two copies"),
        ("Owned Seasons", "For shows, like 1-5 or 1, 3"),
        ("Seasons Watched", "For shows, like 1-3"),
        ("Your custom fields", "A column named like the field"),
    ]

    /// Every header name the importer reads itself, plus columns the exporter
    /// writes that aren't imported. Anything else may be a custom field.
    static let knownHeaders: Set<String> = [
        "title", "name", "movie", "film", "year", "release year", "service", "platform", "type", "kind",
        "format", "media", "copy", "rating", "film rating", "mpaa", "certificate", "watched", "last watched",
        "date watched", "watched date", "where", "stored", "storage", "shelf location", "place", "tags", "tag",
        "labels", "times watched", "my rating", "review", "director", "cast", "genres", "notes", "note",
        "comments", "edition", "owned seasons", "seasons owned", "seasons watched", "watched seasons",
    ]

    struct Result: Sendable {
        var titles: [ImportedTitle]
        /// Rows without a title.
        var skippedRows: Int
    }

    /// Parses a collection spreadsheet.
    /// - Parameters:
    ///   - shelf: The (title, year) pairs already on the shelf, to flag duplicates.
    static func parse(csv: String, catalog: [Movie], shelf: [(title: String, year: Int?)]) -> Result {
        var titles: [ImportedTitle] = []
        var skipped = 0

        for record in CSVParser.parseRecords(csv) {
            guard let title = ImportParsing.value(record, ["title", "name", "movie", "film"]) else {
                skipped += 1
                continue
            }
            let year = ImportParsing.value(record, ["year", "release year"]).flatMap { Int($0.prefix(4)) }
            let match = TitleMatcher.findMovie(title: title, year: year, in: catalog)
            let service = ImportParsing.service(ImportParsing.value(record, ["service", "platform"]))
            let kindText = ImportParsing.value(record, ["type", "kind"]).map(TitleMatcher.normalize)
            let kind: TitleKind = ["tv", "tv show", "show", "series"].contains(kindText ?? "") ? .tvShow : .movie
            let watched = watchedDate(ImportParsing.value(record, ["watched", "last watched", "date watched", "watched date"]))

            titles.append(
                ImportedTitle(
                    title: match?.title ?? title,
                    year: year ?? match?.year,
                    kind: kind,
                    format: ImportParsing.format(ImportParsing.value(record, ["format", "media", "copy"]))
                        ?? inferredFormat(for: service),
                    service: service,
                    filmRating: ImportParsing.value(record, ["rating", "film rating", "mpaa", "certificate"])
                        .flatMap { FilmRating(rawValue: $0.uppercased()) } ?? match?.filmRating,
                    lastWatched: watched?.date,
                    watchedPrecision: watched?.precision ?? .day,
                    locationName: ImportParsing.value(record, ["where", "stored", "storage", "shelf location", "place"]),
                tagNames: (ImportParsing.value(record, ["tags", "tag", "labels"]) ?? "")
                    .split(separator: ",").map { String($0).cleanedTagName }.filter { !$0.isEmpty },
                physicalMedia: PhysicalMedia.parse(ImportParsing.value(record, ["format", "media", "copy"])) ?? .dvd,
                notes: ImportParsing.value(record, ["notes", "note", "comments"]) ?? "",
                edition: ImportParsing.value(record, ["edition"]) ?? "",
                ownedSeasons: ImportParsing.seasons(ImportParsing.value(record, ["owned seasons", "seasons owned"])),
                watchedSeasons: ImportParsing.seasons(ImportParsing.value(record, ["seasons watched", "watched seasons"])),
                catalogMatch: match,
                    isAlreadyOnShelf: shelf.contains { TitleMatcher.isSameTitle($0.title, year: $0.year, as: title, year: year) },
                    otherCells: record.filter { !knownHeaders.contains($0.key.trimmed.lowercased()) && !$0.value.trimmed.isEmpty }
                ))
        }
        return Result(titles: titles, skippedRows: skipped)
    }

    /// With no format given: a subscription-only service means streaming, a
    /// store means a digital copy, and nothing means a disc.
    private static func inferredFormat(for service: StreamingService?) -> MediaFormat {
        guard let service else { return .dvd }
        if MediaFormat.streaming.allowedServices.contains(service), !MediaFormat.digital.allowedServices.contains(service) {
            return .streaming
        }
        return .digital
    }

    /// A date (full, "2019-03", or "2019"), or "yes"/"x"/"true" meaning
    /// watched at some point, on a date nobody wrote down.
    static func watchedDate(_ text: String?) -> (date: Date, precision: WatchDatePrecision)? {
        guard let text = text?.trimmed, !text.isEmpty else { return nil }
        if let partial = ImportParsing.partialDate(text) { return partial }
        return ["yes", "y", "x", "true", "watched"].contains(text.lowercased()) ? (.now, .unknown) : nil
    }
}

// MARK: - Letterboxd import

/// One film from a Letterboxd export, merged across files.
nonisolated struct LetterboxdEntry: Identifiable, Hashable, Sendable {
    var id: String { "\(TitleMatcher.normalize(name))-\(year.map(String.init) ?? "")" }
    var name: String
    var year: Int?
    /// Letterboxd ratings are already 0.5–5 in half stars.
    var rating: Double?
    /// The most recent watch (or log) date.
    var watchedDate: Date?
    /// Every day it was watched, from diary and review rows (one row per
    /// watch, including rewatches). Oldest first.
    var watchDates: [Date] = []
    var reviewText: String?
}

nonisolated enum LetterboxdImporter {

    /// Reads ratings.csv, diary.csv, reviews.csv, or watched.csv from a
    /// Letterboxd export. Several files can be combined; for each film every
    /// diary watch, the most recent watched date, a rating, and any review
    /// text are kept.
    static func parse(csvFiles: [String]) -> [LetterboxdEntry] {
        var entries: [String: LetterboxdEntry] = [:]
        var order: [String] = []

        for csv in csvFiles {
            for record in CSVParser.parseRecords(csv) {
                guard let name = ImportParsing.value(record, ["name", "title", "film"]) else { continue }
                let year = ImportParsing.value(record, ["year"]).flatMap { Int($0.prefix(4)) }
                // diary and reviews files have a real "Watched Date"; ratings and
                // watched files only have "Date" (when it was logged).
                let diaryWatch = ImportParsing.date(ImportParsing.value(record, ["watched date"]))
                let watched = diaryWatch ?? ImportParsing.date(ImportParsing.value(record, ["date"]))
                let rating = ImportParsing.value(record, ["rating"]).flatMap(Double.init).map(Review.normalized)
                let review = ImportParsing.value(record, ["review"])

                var entry = LetterboxdEntry(name: name, year: year)
                if let existing = entries[entry.id] {
                    entry = existing
                } else {
                    order.append(entry.id)
                }
                if let watched, watched > (entry.watchedDate ?? .distantPast) { entry.watchedDate = watched }
                // The same watch can appear in both diary.csv and reviews.csv.
                if let diaryWatch, !entry.watchDates.contains(where: { Calendar.current.isDate($0, inSameDayAs: diaryWatch) }) {
                    entry.watchDates.append(diaryWatch)
                    entry.watchDates.sort()
                }
                if let rating { entry.rating = rating }
                if let review { entry.reviewText = review }
                entries[entry.id] = entry
            }
        }
        return order.compactMap { entries[$0] }
    }
}
