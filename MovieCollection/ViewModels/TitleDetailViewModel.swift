//
//  TitleDetailViewModel.swift
//  MovieCollection
//
//  Purpose: Display values and quick actions for one title's detail screen:
//  watched and reviewed check-offs, watch history, tags, where a disc is,
//  who in the family has seen it (with their own ratings), and for streaming
//  titles, ways to own it instead.
//  Used in: TitleDetailView.
//

import Foundation
import Observation
import SwiftData

@Observable
final class TitleDetailViewModel {
    let titleID: PersistentIdentifier
    /// Opened from Tonight: shows "Tonight's pick" and "Pick another".
    let fromTonight: Bool
    var isEditing = false
    /// True when the sheet was opened from "Write a review".
    private(set) var editStartsWithReview = false

    func startEditing(writingReview: Bool = false) {
        editStartsWithReview = writingReview
        isEditing = true
    }

    let appModel: AppViewModel

    init(titleID: PersistentIdentifier, fromTonight: Bool, appModel: AppViewModel) {
        self.titleID = titleID
        self.fromTonight = fromTonight
        self.appModel = appModel
    }

    /// The title, or nil if it has been removed from the shelf.
    var title: OwnedTitle? { appModel.title(with: titleID) }

    // MARK: - Quick check-offs (no Edit sheet needed)

    /// The rating a quick "Reviewed" check starts with, before the user adjusts the stars.
    static let quickReviewRating = 3.0

    /// Shown before unchecking "Reviewed" would delete written review text.
    var isConfirmingReviewRemoval = false

    var isWatched: Bool { title?.isWatched ?? false }
    var isReviewed: Bool { title?.isReviewed ?? false }
    var rating: Double { title?.review?.rating ?? 0 }

    /// Shown before unchecking "Watched" would remove more than one watch.
    var isConfirmingWatchClear = false

    /// The watch just checked off, while the "When did you watch it?" sheet is up.
    var datingWatch: WatchEvent?

    /// Checking saves a watch right away with an unknown date (the one-tap
    /// check-off), then asks when it was. Unchecking removes the watch
    /// history, asking first if there's more than one watch.
    func setWatched(_ watched: Bool) {
        guard let title, watched != isWatched else { return }
        if watched {
            guard appModel.logWatch(of: title, precision: .unknown) else { return }
            datingWatch = title.sortedWatches.first { !$0.isDateKnown }
        } else if title.watchCount > 1 {
            isConfirmingWatchClear = true
        } else {
            appModel.clearWatches(of: title)
        }
    }

    /// Saves the date from the "When did you watch it?" sheet.
    func saveDate(_ date: Date, precision: WatchDatePrecision, for watch: WatchEvent) {
        // "Don't know" is what it already is.
        guard precision != .unknown else { return }
        appModel.updateWatch(watch, date: date, precision: precision, note: watch.note)
    }

    /// Removes every watch after the user confirms.
    func confirmWatchClear() {
        guard let title else { return }
        appModel.clearWatches(of: title)
    }

    // MARK: - Watch history

    /// The watch being edited in the watch sheet, or nil when logging a new one.
    private(set) var editingWatch: WatchEvent?
    /// Logging a watch for this family member, without the user.
    private(set) var loggingFor: FamilyMember?
    var isShowingWatchSheet = false

    /// Opens the watch sheet for a new watch: the user's, or one only a family member was at.
    func startLoggingWatch(for member: FamilyMember? = nil) {
        editingWatch = nil
        loggingFor = member
        isShowingWatchSheet = true
    }

    func startEditing(_ watch: WatchEvent) {
        editingWatch = watch
        loggingFor = nil
        isShowingWatchSheet = true
    }

    /// Saves the watch sheet: a new watch, or changes to the one being edited,
    /// with the family members who were there.
    func saveWatch(date: Date, precision: WatchDatePrecision = .day, note: String, viewers: [FamilyMember]) {
        guard let title else { return }
        if let editingWatch {
            appModel.updateWatch(editingWatch, date: date, precision: precision, note: note, viewers: viewers)
        } else if let loggingFor {
            // Their watch, not the user's: it doesn't count toward the user's own.
            let everyone = viewers.contains { $0.id == loggingFor.id } ? viewers : [loggingFor] + viewers
            appModel.logWatch(of: title, on: date, precision: precision, note: note, viewers: everyone, includesYou: false)
        } else {
            appModel.logWatch(of: title, on: date, precision: precision, note: note, viewers: viewers)
        }
    }

    // MARK: - On the shelf or not

    /// False for a title the user has watched or reviewed but doesn't own.
    var isOnShelf: Bool { title?.isOnShelf ?? true }

    /// Puts a title from the user's history on the shelf in this format.
    func addToShelf(as format: MediaFormat) {
        guard let title else { return }
        appModel.addToShelf(title, format: format)
    }

    func deleteWatch(_ watch: WatchEvent) {
        appModel.deleteWatch(watch)
    }

    /// History rows newest first, numbered oldest first: "3rd watch", "2nd watch", "1st watch".
    struct WatchRow: Identifiable {
        let watch: WatchEvent
        let label: String
        var id: PersistentIdentifier { watch.persistentModelID }
    }

    var watchRows: [WatchRow] {
        guard let title else { return [] }
        let newestFirst = title.sortedWatches
        return newestFirst.enumerated().map { offset, watch in
            let label = watch.season.map { "Season \($0)" } ?? "\(WatchHistoryText.ordinal(newestFirst.count - offset)) watch"
            return WatchRow(watch: watch, label: label)
        }
    }

    // MARK: - TV seasons

    /// One chip in the season grid.
    struct SeasonChip: Identifiable, Equatable {
        let number: Int
        /// How many times the user has watched it (0 if not yet).
        let watchCount: Int
        /// Counts as watched because the whole show was marked watched.
        let isCoveredByShow: Bool
        let isOwned: Bool
        var id: Int { number }
        var isWatched: Bool { watchCount > 0 || isCoveredByShow }
    }

    /// The season grid for a show, or empty for a movie (or a show TMDB has
    /// no seasons for).
    var seasonChips: [SeasonChip] {
        guard let title, title.isShow else { return [] }
        let counts = title.seasonWatchCounts
        let whole = title.hasWatchedWholeShow
        let owned = Set(title.ownedSeasons)
        return title.seasonNumbers.map {
            SeasonChip(number: $0, watchCount: counts[$0] ?? 0, isCoveredByShow: whole, isOwned: owned.contains($0))
        }
    }

    /// Watched seasons out of all of them, for the progress bar.
    var seasonProgress: (watched: Int, total: Int)? { title?.seasonProgress }

    /// "Pick up with Season 4", while a show is part-watched.
    var nextSeasonText: String? { title?.nextSeason.map { "Pick up with Season \($0)" } }

    /// Tapping a season logs it as watched, with an unknown date.
    func logSeason(_ number: Int) {
        guard let title else { return }
        appModel.logSeasonWatch(of: title, season: number)
    }

    /// Opens the "When did you watch it?" sheet for a season's newest watch,
    /// logging one first if it hasn't been watched.
    func dateSeason(_ number: Int) {
        guard let title else { return }
        let existing = title.sortedWatches.first { $0.season == number }
        datingWatch = existing ?? appModel.logSeasonWatch(of: title, season: number)
    }

    func clearSeason(_ number: Int) {
        guard let title else { return }
        appModel.clearWatches(of: title, season: number)
    }

    /// Checks TMDB for new seasons when the screen opens.
    func refreshSeasons() async {
        guard let title, title.isShow else { return }
        await appModel.refreshSeasons(of: title)
    }

    /// "with Sam and Riley", or nil if no family member was marked as there.
    static func viewersText(for watch: WatchEvent) -> String? {
        let names = watch.viewers.sorted { $0.sortOrder < $1.sortOrder }.map(\.name)
        guard !names.isEmpty else { return nil }
        return "with " + names.formatted(.list(type: .and))
    }

    // MARK: - Family

    /// One family member's row: seen or not, their last watch, and their stars.
    struct FamilyRow: Identifiable {
        let member: FamilyMember
        let hasSeen: Bool
        let detail: String
        let rating: Double?
        var id: UUID { member.id }
    }

    var familyRows: [FamilyRow] {
        guard let title else { return [] }
        return appModel.familyMembers.map { member in
            FamilyRow(
                member: member,
                hasSeen: title.hasBeenSeen(by: member),
                detail: Self.familyDetail(for: member, title: title),
                rating: title.familyRating(for: member)
            )
        }
    }

    /// "Last watched Oct 21, 2026 · 2 times", "Seen", or "Not seen yet".
    static func familyDetail(for member: FamilyMember, title: OwnedTitle) -> String {
        guard title.hasBeenSeen(by: member) else { return "Not seen yet" }
        guard let watch = title.lastDatedWatch(by: member) else { return "Seen" }
        let count = title.watches(seenBy: member).count
        return count > 1 ? "Last watched \(watch.dateText) · \(count) times" : "Last watched \(watch.dateText)"
    }

    /// "Not seen by: Sam, Riley", "Everyone has seen it", or nil with no family.
    var familySummary: String? {
        guard let title, appModel.hasFamily else { return nil }
        let notSeen = appModel.names(notSeen: title)
        return notSeen.isEmpty ? "Everyone has seen it" : "Not seen by: \(notSeen.joined(separator: ", "))"
    }

    /// Set before unchecking someone who was at logged watches or rated it.
    var confirmingUnseen: FamilyMember?

    /// Checking marks them seen. Unchecking clears their rating and takes them
    /// off this title's watches, asking first if that loses anything.
    func setSeen(_ seen: Bool, by member: FamilyMember) {
        guard let title, seen != title.hasBeenSeen(by: member) else { return }
        if !seen, !title.watches(seenBy: member).isEmpty || title.familyRating(for: member) != nil {
            confirmingUnseen = member
        } else {
            appModel.setSeen(seen, by: member, title: title)
        }
    }

    func confirmUnseen() {
        guard let title, let member = confirmingUnseen else { return }
        appModel.setSeen(false, by: member, title: title)
        confirmingUnseen = nil
    }

    /// e.g. "Sam's rating and 2 watches will be cleared."
    var unseenMessage: String {
        guard let title, let member = confirmingUnseen else { return "" }
        let watches = title.watches(seenBy: member).count
        var parts: [String] = []
        if title.familyRating(for: member) != nil { parts.append("their rating is cleared") }
        if watches > 0 { parts.append("they come off \(watches) logged \(watches == 1 ? "watch" : "watches")") }
        let sentence = parts.joined(separator: ", and ")
        return sentence.prefix(1).uppercased() + sentence.dropFirst() + "."
    }

    func setFamilyRating(_ rating: Double?, by member: FamilyMember) {
        guard let title, rating != title.familyRating(for: member) else { return }
        appModel.setFamilyRating(rating, by: member, title: title)
    }

    // MARK: - Own it instead

    enum OwnItState: Equatable {
        case loading
        /// Where-to-buy data from TMDB.
        case known(PurchaseOptions)
        /// No data (no TMDB key, offline, a TV show, or a hand-entered title): search links only.
        case unknown
    }

    private(set) var ownItState: OwnItState = .loading

    /// Streaming titles get the card, unless it's turned off in Settings.
    var showsOwnItInstead: Bool {
        title?.format == .streaming && appModel.showsOwnItSuggestions
    }

    func loadOwnItInstead() async {
        guard let title, showsOwnItInstead else { return }
        ownItState = .loading
        ownItState = await appModel.purchaseOptions(for: title).map(OwnItState.known) ?? .unknown
    }

    // MARK: - Tags and location

    var isPickingTags = false
    /// The copy the Move sheet is open for.
    var movingCopy: CopyRef?
    /// The Move sheet opened from Loan out, starting on Loaned out.
    private(set) var moveStartsLoanedOut = false

    /// Opens the Move sheet for a copy (the only physical one if not given);
    /// `loaning` starts it on Loaned out.
    func startMoving(_ copy: (any CopyDetails)? = nil, loaning: Bool = false) {
        guard let copy = copy ?? title?.allCopies.first(where: { $0.format.isPhysical }) else { return }
        moveStartsLoanedOut = loaning
        movingCopy = CopyRef(copy)
    }

    // MARK: - Copies

    /// A copy, so a sheet can be opened for it.
    struct CopyRef: Identifiable {
        let copy: any CopyDetails
        init(_ copy: any CopyDetails) { self.copy = copy }
        var id: ObjectIdentifier { ObjectIdentifier(copy) }
    }

    /// The copy being edited, or a new one (`copy == nil`) being added.
    struct CopyEditing: Identifiable {
        let copy: (any CopyDetails)?
        var id: String { copy.map { "\(ObjectIdentifier($0).hashValue)" } ?? "new" }
    }

    /// Every copy, in order: the title's own first, then the extra ones.
    var copies: [CopyRef] { (title?.allCopies ?? []).map(CopyRef.init) }

    var editingCopy: CopyEditing?
    /// The only copy, while "Keep it in your history?" is showing.
    var isConfirmingLastCopyRemoval = false

    func startAddingCopy() { editingCopy = CopyEditing(copy: nil) }
    func startEditing(copy: any CopyDetails) { editingCopy = CopyEditing(copy: copy) }

    /// Saves the copy editor: a new copy, or changes to an existing one.
    func saveCopy(_ draft: CopyDraft, editing copy: (any CopyDetails)?) {
        guard let title else { return }
        if let copy {
            appModel.updateCopy(copy, with: draft)
        } else {
            appModel.addCopy(draft, to: title)
        }
    }

    /// Removes a copy. The last one asks whether to keep the title in history.
    func removeCopy(_ copy: any CopyDetails) {
        guard let title else { return }
        if title.hasSeveralCopies {
            appModel.deleteCopy(copy, of: title)
        } else {
            isConfirmingLastCopyRemoval = true
        }
    }

    /// Answers "Keep it in your history?" after removing the last copy.
    func removeLastCopy(keepingHistory: Bool) {
        guard let title else { return }
        appModel.removeFromShelf(title, keepingHistory: keepingHistory && appModel.hasHistory(title))
    }

    /// "Seasons 1–3 · Living room", or "Loaned to Sam since Oct 3" for a copy's row.
    static func copyDetail(for copy: any CopyDetails, of title: OwnedTitle) -> String {
        let seasons = title.isShow ? OwnedTitle.seasonsLabel(copy.ownedSeasons, allSeasons: title.seasonNumbers) : nil
        let service = copy.format.needsService ? copy.service?.rawValue : nil
        return [seasons, service, placeText(for: copy)].compactMap { $0 }.joined(separator: " · ")
    }

    func setTags(_ tags: [Tag]) {
        guard let title else { return }
        appModel.setTags(tags, on: title)
    }

    func markReturned(_ copy: (any CopyDetails)? = nil) {
        guard let copy = copy ?? title?.loanedCopies.first else { return }
        appModel.markReturned(copy)
    }

    /// Checking creates a review the user can rate right away. Unchecking removes it,
    /// asking first if she wrote any text.
    func setReviewed(_ reviewed: Bool) {
        guard let title, reviewed != isReviewed else { return }
        if reviewed {
            appModel.saveReview(for: title, rating: Self.quickReviewRating, text: "")
        } else if let text = title.review?.text, !text.isEmpty {
            isConfirmingReviewRemoval = true
        } else {
            appModel.deleteReview(for: title)
        }
    }

    /// Removes the review after the user confirms.
    func confirmReviewRemoval() {
        guard let title else { return }
        appModel.deleteReview(for: title)
    }

    /// Shows the review-only note sheet.
    var isWritingNote = false
    /// Shows the sheet for the user's own notes about the title.
    var isEditingNotes = false

    func saveNotes(_ notes: String) {
        guard let title else { return }
        appModel.setNotes(notes, on: title)
    }

    /// The current review note, or empty.
    var reviewNote: String { title?.review?.text ?? "" }

    /// Saves the rating and note from the note sheet.
    func saveNote(rating: Double, note: String) {
        guard let title else { return }
        appModel.saveReview(for: title, rating: rating, text: note)
    }

    /// Updates the star rating from the inline picker, keeping any written text.
    /// Rating a title that has no review yet starts one.
    func setRating(_ rating: Double) {
        guard let title, rating != title.review?.rating else { return }
        appModel.saveReview(for: title, rating: rating, text: title.review?.text ?? "")
    }

    /// The user's name in the people box: their profile name, or "You" for a guest.
    var yourName: String {
        guard let profile = appModel.profile, !profile.isGuest, !profile.name.trimmed.isEmpty else { return "You" }
        return profile.name
    }

    /// The lists this title is on, e.g. "Want to watch, Watched", or nil if none.
    var listNames: String? {
        guard let title else { return nil }
        let names = appModel.lists(containing: title).map(\.name)
        return names.isEmpty ? nil : names.joined(separator: ", ")
    }

    /// "DVD", "Digital · Apple TV", or "Streaming · Netflix" for the top of the screen.
    var formatText: String {
        guard let title else { return "" }
        // Several copies: "DVD + Digital" (each copy's row has the details).
        if title.hasSeveralCopies { return title.copySummary }
        return [title.formatName, title.service?.shortName].compactMap { $0 }.joined(separator: " · ")
    }

    // MARK: - Display values

    struct InfoRow: Identifiable {
        let label: String
        let value: String
        var id: String { label }
    }

    /// The details list at the bottom: title, rating, director, year, cast.
    var infoRows: [InfoRow] {
        guard let title else { return [] }
        return [InfoRow(label: "Title", value: title.title)] + Self.detailRows(for: title)
    }

    /// e.g. "Romance, Drama · 1h 39m", or nil with neither.
    var genreAndRuntime: String? {
        guard let title else { return nil }
        let parts = [
            title.genres.isEmpty ? nil : title.genres.prefix(3).joined(separator: ", "),
            title.runtime.map(TitleDisplay.runtimeText(minutes:)),
        ].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// Rating, director, year, and cast.
    static func detailRows(for title: OwnedTitle) -> [InfoRow] {
        [
            InfoRow(label: "Rating", value: title.filmRating?.label ?? "Not set"),
            InfoRow(label: title.kind.directorLabel, value: title.director.isEmpty ? "Unknown" : title.director),
            InfoRow(label: "Year", value: title.year.map(String.init) ?? "Unknown"),
            InfoRow(label: "Cast", value: title.cast.isEmpty ? "Unknown" : title.cast.joined(separator: ", ")),
        ]
    }

    /// "Last watched Sep 25, 2024", "Last watched Mar 2019 · 3 times",
    /// "Watched, date unknown", or "Not watched yet".
    static func watchedLabel(for title: OwnedTitle) -> String {
        let count = title.watchCount
        guard count > 0 else { return "Not watched yet" }
        if title.isWatchingShow, let progress = title.seasonProgress {
            return "Watching · \(progress.watched) of \(progress.total) seasons"
        }
        let times = count > 1 ? " · \(count) times" : ""
        if let watch = title.lastDatedWatch {
            return "Last watched \(watch.dateText)\(times)"
        }
        if let date = title.lastWatched {
            return "Last watched \(date.displayText)\(times)"
        }
        return "Watched, date unknown\(times)"
    }

    /// Where a disc physically is: "Shelf", "Living room cabinet", or
    /// "Loaned to Sam since Oct 3, 2026". Nil for digital and streaming.
    static func placeText(for title: any CopyDetails) -> String? {
        guard title.format.isPhysical, let location = title.storageLocation else { return nil }
        guard location.role == .loanedOut else { return location.name }
        let who = title.loanedTo.map { "Loaned to \($0)" } ?? location.name
        return title.loanedOn.map { "\(who) since \($0.displayText)" } ?? who
    }

    /// "Due back Nov 23, 2026" or "Overdue since Nov 23, 2026" for a loan with
    /// a date. Its own tag, since it doesn't fit on one line with the loan text.
    static func dueText(for title: any CopyDetails) -> String? {
        guard title.isLoanedOut, let due = title.loanDueOn else { return nil }
        return "\(title.isLoanOverdue ? "Overdue since" : "Due back") \(due.displayText)"
    }

    var watchedLabel: String {
        guard let title else { return "" }
        return Self.watchedLabel(for: title)
    }

    var locationNote: String {
        guard let title else { return "" }
        return title.format.note(service: title.service)
    }
}
