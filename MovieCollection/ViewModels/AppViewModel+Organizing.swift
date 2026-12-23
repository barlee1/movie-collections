//
//  AppViewModel+Organizing.swift
//  MovieCollection
//
//  Purpose: The app-wide actions for watch history, physical locations, and
//  tags. Each one saves through CollectionStore and refreshes the shelf, so
//  every screen updates; a failure shows the usual error alert.
//  Used in: Detail, forms, importers, Settings › Locations and Tags.
//

import Foundation

extension AppViewModel {

    // MARK: - Notes

    /// Saves the user's own notes about a title (not the review).
    @discardableResult
    func setNotes(_ notes: String, on title: OwnedTitle) -> Bool {
        perform("save your notes") {
            title.notes = notes.trimmed
            try store.save()
        }
    }

    // MARK: - Watch history

    /// Logs a watch. `precision: .unknown` is the one-tap "Watched": the
    /// date only orders it until the user says when (see WatchDateSheet).
    @discardableResult
    func logWatch(
        of title: OwnedTitle, on date: Date = .now, precision: WatchDatePrecision = .day, note: String = "",
        viewers: [FamilyMember] = [], includesYou: Bool = true
    ) -> Bool {
        perform("log that watch") {
            try store.logWatch(
                of: title, on: min(date, .now), precision: precision, note: note, viewers: viewers, includesYou: includesYou)
        }
    }

    /// Logs one season of a show as watched, with an unknown date (it can be
    /// set from the season's menu or the watch history). Returns the watch.
    @discardableResult
    func logSeasonWatch(of title: OwnedTitle, season: Int) -> WatchEvent? {
        var watch: WatchEvent?
        perform("log that season") {
            watch = try store.logWatch(of: title, on: .now, precision: .unknown, season: season)
        }
        return watch
    }

    /// Removes the user's watches of one season.
    @discardableResult
    func clearWatches(of title: OwnedTitle, season: Int) -> Bool {
        perform("remove that season's watches") { try store.clearWatches(of: title, season: season) }
    }

    /// Updates a show's season count from TMDB, so a new season shows up
    /// (and a show watched to the end becomes Watching again).
    func refreshSeasons(of title: OwnedTitle) async {
        guard title.isShow, let id = title.catalogID, let remoteCatalog,
            let details = try? await remoteCatalog.tvDetails(id: id)
        else { return }
        remember(details)
        let count = details.trackedSeasons.count
        guard count > 0 else { return }
        perform("update the seasons") { try store.setSeasonCount(count, on: title) }
    }

    /// Nil `viewers` keeps who was there as it is.
    @discardableResult
    func updateWatch(
        _ watch: WatchEvent, date: Date, precision: WatchDatePrecision = .day, note: String, viewers: [FamilyMember]? = nil
    ) -> Bool {
        perform("update that watch") {
            try store.updateWatch(watch, date: min(date, .now), precision: precision, note: note, viewers: viewers)
        }
    }

    // MARK: - Titles off the shelf

    /// The user's title for a movie, creating an off-shelf one if they don't
    /// have it yet, so it can be watched, reviewed, or listed without owning it.
    func historyTitle(for movie: Movie) -> OwnedTitle? {
        if let existing = existingTitle(for: movie) { return existing }
        var created: OwnedTitle?
        _ = perform("save \(movie.title)") {
            let title = store.insertOffShelf(movie)
            try store.linkListEntries(to: title)
            try store.save()
            created = title
        }
        return created
    }

    /// Marks a movie watched, on the shelf or not, with an unknown date.
    /// Returns the watch so the caller can ask when it was.
    @discardableResult
    func markWatched(_ movie: Movie) -> WatchEvent? {
        guard let title = historyTitle(for: movie) else { return nil }
        guard logWatch(of: title, precision: .unknown) else { return nil }
        // Unknown-date watches sort last, newest logged first.
        return title.sortedWatches.first { !$0.isDateKnown }
    }

    /// Saves a review of a movie, on the shelf or not.
    @discardableResult
    func review(_ movie: Movie, rating: Double, text: String = "") -> OwnedTitle? {
        guard let title = historyTitle(for: movie), saveReview(for: title, rating: rating, text: text) else { return nil }
        return title
    }

    /// Whether removing this title should ask "Keep it in your history?":
    /// it has watches, a review, or family ratings worth keeping.
    func hasHistory(_ title: OwnedTitle) -> Bool {
        title.isWatched || title.isReviewed || !title.familyRatings.isEmpty || !title.watches.isEmpty
    }

    /// Takes a title off the shelf. With `keepingHistory`, its watches and
    /// review stay (and it stays in Watched and Reviewed); otherwise it's deleted.
    @discardableResult
    func removeFromShelf(_ title: OwnedTitle, keepingHistory: Bool) -> Bool {
        guard keepingHistory else { return remove(title) }
        return perform("remove \(title.title)") { try store.moveOffShelf(title) }
    }

    /// Puts a title from the user's history on the shelf. Its history stays.
    @discardableResult
    func addToShelf(_ title: OwnedTitle, format: MediaFormat, service: StreamingService? = nil) -> Bool {
        perform("add \(title.title)") { try store.moveOnShelf(title, format: format, service: service) }
    }

    @discardableResult
    func deleteWatch(_ watch: WatchEvent) -> Bool {
        perform("remove that watch") { try store.deleteWatch(watch) }
    }

    /// Removes every watch of a title, so it's "not watched yet" again.
    @discardableResult
    func clearWatches(of title: OwnedTitle) -> Bool {
        perform("clear the watch history") { try store.clearWatches(of: title) }
    }

    // MARK: - Locations

    /// Changes how the user has a title. A disc gets a place; digital and streaming lose theirs.
    @discardableResult
    func updateFormat(of title: OwnedTitle, format: MediaFormat, service: StreamingService?) -> Bool {
        perform("save \(title.title)") { try store.updateFormat(of: title, format: format, service: service) }
    }

    func location(_ role: BuiltInLocation) -> StorageLocation? {
        locations.first { $0.role == role }
    }

    @discardableResult
    func addLocation(named name: String) -> StorageLocation? {
        let cleaned = name.cleanedTagName
        guard !cleaned.isEmpty else { return nil }
        var added: StorageLocation?
        _ = perform("add that location") { added = try store.addLocation(named: cleaned) }
        return added
    }

    @discardableResult
    func renameLocation(_ location: StorageLocation, to name: String) -> Bool {
        let cleaned = name.cleanedTagName
        guard !cleaned.isEmpty else { return false }
        return perform("rename that location") { try store.renameLocation(location, to: cleaned) }
    }

    @discardableResult
    func reorderLocations(_ ordered: [StorageLocation]) -> Bool {
        perform("reorder your locations") { try store.reorderLocations(ordered) }
    }

    @discardableResult
    func deleteLocation(_ location: StorageLocation) -> Bool {
        perform("delete that location") { try store.deleteLocation(location) }
    }

    /// Moves a disc. Loaned out records who has it, since when, and when it's
    /// due back. A due date asks for notification permission the first time.
    @discardableResult
    func move(
        _ title: any CopyDetails, to location: StorageLocation, loanedTo borrower: String? = nil,
        on date: Date = .now, dueBack: Date? = nil
    ) -> Bool {
        let isLoan = location.role == .loanedOut
        let moved = perform("move that copy") {
            try store.move(title, to: location, loanedTo: borrower, on: date, dueBack: isLoan ? dueBack : nil)
        }
        if moved, isLoan, dueBack != nil {
            // Schedule again once permission is answered, so this first reminder isn't missed.
            let reminders = loanReminders
            let loans = LoanReminder.reminders(for: titles)
            Task {
                await reminders.requestPermissionIfNeeded()
                await reminders.sync(loans)
            }
        }
        return moved
    }

    @discardableResult
    func markReturned(_ title: any CopyDetails) -> Bool {
        perform("mark it returned") { try store.markReturned(title) }
    }

    /// Titles with a copy loaned out, oldest loan first.
    var loanedOutTitles: [OwnedTitle] {
        titles.filter(\.hasLoanedCopy).sorted { ($0.oldestLoan ?? .distantPast) < ($1.oldestLoan ?? .distantPast) }
    }

    // MARK: - Tags

    /// The tag with this name (ignoring capitals), made new if needed.
    @discardableResult
    func findOrCreateTag(named name: String) -> Tag? {
        var found: Tag?
        _ = perform("add that tag") { found = try store.findOrCreateTag(named: name) }
        return found
    }

    @discardableResult
    func setTags(_ tags: [Tag], on title: OwnedTitle) -> Bool {
        perform("save the tags") { try store.setTags(tags, on: title) }
    }

    /// Gives a tag exactly these titles (from the tag's own screen).
    @discardableResult
    func setTitles(_ titles: [OwnedTitle], for tag: Tag) -> Bool {
        perform("save the tag's titles") { try store.setTitles(titles, for: tag) }
    }

    /// Takes a tag off one title.
    @discardableResult
    func removeTag(_ tag: Tag, from title: OwnedTitle) -> Bool {
        setTags(title.tags.filter { $0 !== tag }, on: title)
    }

    /// Renaming to an existing tag's name merges the two.
    @discardableResult
    func renameTag(_ tag: Tag, to name: String) -> Bool {
        perform("rename that tag") { try store.renameTag(tag, to: name) }
    }

    @discardableResult
    func recolorTag(_ tag: Tag, colorIndex: Int) -> Bool {
        perform("change that tag's color") { try store.recolorTag(tag, colorIndex: colorIndex) }
    }

    @discardableResult
    func mergeTag(_ source: Tag, into target: Tag) -> Bool {
        perform("merge those tags") { try store.mergeTag(source, into: target) }
    }

    @discardableResult
    func deleteTag(_ tag: Tag) -> Bool {
        perform("delete that tag") { try store.deleteTag(tag) }
    }
}
