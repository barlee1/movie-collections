//
//  EditTitleViewModel.swift
//  MovieCollection
//
//  Purpose: Draft edits for everything about a title: its name, type, year,
//  runtime, director, cast, genres, overview, and notes; format, service, where
//  a disc is (and who borrowed it), film rating, tags, custom fields, and the
//  user's review. Watch history is edited right on the detail screen, and the
//  poster from the poster's menu there. Nothing is saved until Save is tapped.
//  Used in: EditTitleView.
//

import Foundation
import Observation

@Observable
final class EditTitleViewModel {
    // MARK: Movie info
    var name: String
    var kind: TitleKind {
        didSet {
            // Movie and TV ratings differ (PG-13 vs TV-14), so clear one that no longer applies.
            if let filmRating, !kind.ratingOptions.contains(filmRating) { self.filmRating = nil }
        }
    }
    var yearText: String
    var runtimeText: String
    var director: String
    /// One name per line, in billing order.
    var castText: String
    /// Comma-separated genres.
    var genresText: String
    var overview: String
    var notes: String

    // MARK: How the user has it
    var format: MediaFormat {
        didSet {
            // Drop a service that doesn't fit the new format (e.g. Netflix on a DVD).
            if let service, !format.allowedServices.contains(service) { self.service = nil }
            if format.isPhysical, location == nil { location = appModel.location(.shelf) }
        }
    }
    var service: StreamingService?
    /// DVD, Blu-ray, VHS, or Other, for a physical copy.
    var physicalMedia: PhysicalMedia
    /// For a show: the seasons this copy covers.
    var ownedSeasons: [Int]
    /// Where the disc is. Only used for physical copies.
    var location: StorageLocation?
    var loanedTo: String
    var loanedOn: Date
    var dueBack: Date?
    var filmRating: FilmRating?
    var tags: [Tag]
    var hasReview: Bool
    var rating: Double
    var reviewText: String
    /// Values for the user's custom fields (by `CustomField.id`).
    var customDrafts: [UUID: CustomValueDraft]

    let title: OwnedTitle
    /// The draft as it was when editing started, to tell whether anything changed.
    @ObservationIgnored private var original: Draft?
    private let appModel: AppViewModel

    /// - Parameter startWithReview: Turns the review on right away (used by "Write a review").
    init(title: OwnedTitle, appModel: AppViewModel, startWithReview: Bool = false) {
        self.title = title
        self.appModel = appModel
        name = title.title
        kind = title.kind
        yearText = title.year.map(String.init) ?? ""
        runtimeText = title.runtime.map(String.init) ?? ""
        director = title.director
        castText = title.cast.joined(separator: "\n")
        genresText = title.genres.joined(separator: ", ")
        overview = title.overview
        notes = title.notes
        format = title.format
        physicalMedia = title.physicalMedia
        ownedSeasons = title.ownedSeasons
        service = title.service
        location = title.storageLocation ?? (title.format.isPhysical ? appModel.location(.shelf) : nil)
        loanedTo = title.loanedTo ?? ""
        loanedOn = title.loanedOn ?? .now
        dueBack = title.loanDueOn
        filmRating = title.filmRating
        tags = title.sortedTags
        hasReview = title.review != nil || startWithReview
        rating = title.review?.rating ?? 3
        reviewText = title.review?.text ?? ""
        customDrafts = Dictionary(
            uniqueKeysWithValues: appModel.customFields.map { field in
                let value = title.customValue(for: field)
                return (field.id, CustomValueDraft(text: value?.text, number: value?.number, flag: value?.flag, date: value?.date))
            })
        original = draft
    }

    /// The editable values, compared to know whether to ask before discarding.
    private struct Draft: Equatable {
        var info: [String]
        var kind: TitleKind
        var format: MediaFormat
        var physicalMedia: PhysicalMedia
        var ownedSeasons: [Int]
        var service: StreamingService?
        var locationID: UUID?
        var loanedTo: String
        var loanedOn: Date
        var dueBack: Date?
        var filmRating: FilmRating?
        var tagIDs: [UUID]
        var hasReview: Bool
        var rating: Double
        var reviewText: String
        var customDrafts: [UUID: CustomValueDraft]
    }

    private var draft: Draft {
        Draft(
            info: [name, yearText, runtimeText, director, castText, genresText, overview, notes], kind: kind,
            format: format, physicalMedia: physicalMedia, ownedSeasons: ownedSeasons, service: service, locationID: location?.id, loanedTo: loanedTo, loanedOn: loanedOn,
            dueBack: dueBack, filmRating: filmRating, tagIDs: tags.map(\.id), hasReview: hasReview, rating: rating,
            reviewText: reviewText, customDrafts: customDrafts)
    }

    /// Whether anything was changed since editing started.
    var hasChanges: Bool { draft != original }

    /// The show's seasons, as far as the app knows.
    var seasonNumbers: [Int] {
        guard kind == .tvShow, let count = title.seasonCount, count > 0 else { return [] }
        return Array(1...count)
    }

    /// Shows owned on disc or as a digital purchase record their seasons.
    var asksForSeasons: Bool { kind == .tvShow && format != .streaming }

    var locationOptions: [StorageLocation] { appModel.locations }
    var customFields: [CustomField] { appModel.customFields }

    /// A binding-friendly draft for one field.
    func customDraft(for field: CustomField) -> CustomValueDraft {
        customDrafts[field.id] ?? CustomValueDraft()
    }
    var isLoanedOut: Bool { location?.role == .loanedOut }

    /// Digital and Streaming titles need a service before saving.
    var needsService: Bool { format.needsService && service == nil }

    // MARK: Validation (the same rules as the Add form)

    private var year: Int? { Int(yearText.trimmed) }
    private var runtime: Int? { Int(runtimeText.trimmed) }

    var nameIsValid: Bool { !name.trimmed.isEmpty }

    var yearIsValid: Bool {
        yearText.trimmed.isEmpty || (year.map { (1870...2100).contains($0) } ?? false)
    }

    var runtimeIsValid: Bool {
        runtimeText.trimmed.isEmpty || (runtime.map { $0 > 0 && $0 < 1000 } ?? false)
    }

    var canSave: Bool { nameIsValid && yearIsValid && runtimeIsValid && !needsService }

    /// Cast from the text box: one per line (commas work too).
    static func names(_ text: String) -> [String] {
        text.split(whereSeparator: { $0 == "\n" || $0 == "," }).map { String($0).trimmed }.filter { !$0.isEmpty }
    }

    /// Writes the draft to the title. Returns true when everything saved.
    func save() -> Bool {
        guard canSave else { return false }
        // Movie info is written straight to the title, then saved with the format below.
        title.title = name.trimmed
        title.kind = kind
        title.year = year
        title.runtime = runtime
        title.director = director.trimmed
        title.cast = Self.names(castText)
        title.genres = genresText.split(separator: ",").map { String($0).trimmed }.filter { !$0.isEmpty }
        title.overview = overview.trimmed
        title.notes = notes.trimmed
        title.filmRating = filmRating
        // A title only in the user's history has no format, place, or fields to save.
        if isOnShelf {
            if format.isPhysical { title.physicalMedia = physicalMedia }
            title.ownedSeasons = asksForSeasons ? ownedSeasons.sorted() : []
            guard appModel.updateFormat(of: title, format: format, service: service) else { return false }
        } else {
            guard appModel.saveChanges(to: title) else { return false }
        }

        if isOnShelf, format.isPhysical, let location {
            let borrower = isLoanedOut ? loanedTo : nil
            let changed =
                location !== title.storageLocation
                || (isLoanedOut
                    && (borrower?.trimmed != title.loanedTo || loanedOn != title.loanedOn || dueBack != title.loanDueOn))
            if changed, !appModel.move(title, to: location, loanedTo: borrower, on: loanedOn, dueBack: dueBack) {
                return false
            }
        }

        if tags.map(\.id) != title.sortedTags.map(\.id), !appModel.setTags(tags, on: title) { return false }

        for field in appModel.customFields where isOnShelf {
            let draft = customDraft(for: field)
            let value = title.customValue(for: field)
            let current = CustomValueDraft(text: value?.text, number: value?.number, flag: value?.flag, date: value?.date)
            if draft != current, !appModel.setCustomValue(draft, for: field, on: title) { return false }
        }

        if hasReview {
            return appModel.saveReview(for: title, rating: rating, text: reviewText.trimmed)
        } else if title.review != nil {
            return appModel.deleteReview(for: title)
        }
        return true
    }

    /// False for a title the user has watched or reviewed but doesn't own:
    /// the form hides how you have it, where it is, and custom fields.
    var isOnShelf: Bool { title.isOnShelf }

    /// Whether removing should offer to keep its watches and review.
    var hasHistory: Bool { appModel.hasHistory(title) }

    /// Takes the title off the shelf. With `keepingHistory` its watches and
    /// review stay (in Watched and Reviewed); otherwise it's deleted with them.
    func removeFromShelf(keepingHistory: Bool = false) -> Bool {
        isOnShelf ? appModel.removeFromShelf(title, keepingHistory: keepingHistory) : appModel.remove(title)
    }
}
