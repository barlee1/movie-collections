//
//  AppViewModel+Lists.swift
//  MovieCollection
//
//  Purpose: Changing the user's lists, custom fields, and posters, through
//  the same save-then-refresh path as everything else, plus filling in TMDB
//  posters for titles that don't have one yet.
//  Used in: Lists tab, Settings › Custom fields, the detail screen and Edit.
//

import Foundation

extension AppViewModel {

    // MARK: - Lists

    @discardableResult
    func addList(named name: String, emoji: String?, colorIndex: Int) -> MovieList? {
        guard !name.trimmed.isEmpty else { return nil }
        var added: MovieList?
        _ = perform("make that list") { added = try store.addList(named: name, emoji: emoji, colorIndex: colorIndex) }
        return added
    }

    @discardableResult
    func updateList(_ list: MovieList, name: String, emoji: String?, colorIndex: Int) -> Bool {
        guard !name.trimmed.isEmpty else { return false }
        return perform("save that list") { try store.updateList(list, name: name, emoji: emoji, colorIndex: colorIndex) }
    }

    @discardableResult
    func reorderLists(_ ordered: [MovieList]) -> Bool {
        perform("reorder your lists") { try store.reorderLists(ordered) }
    }

    @discardableResult
    func deleteList(_ list: MovieList) -> Bool {
        perform("delete that list") { try store.deleteList(list) }
    }

    @discardableResult
    func add(_ title: OwnedTitle, to list: MovieList) -> Bool {
        perform("add \(title.title) to \(list.name)") { try store.add(title, to: list) }
    }

    @discardableResult
    func add(_ movie: Movie, to list: MovieList) -> Bool {
        perform("add \(movie.title) to \(list.name)") { try store.add(movie, to: list) }
    }

    @discardableResult
    func updateNote(_ note: String, on entry: ListEntry) -> Bool {
        perform("save that note") { try store.updateNote(note, on: entry) }
    }

    @discardableResult
    func reorderEntries(_ ordered: [ListEntry]) -> Bool {
        perform("reorder that list") { try store.reorderEntries(ordered) }
    }

    @discardableResult
    func removeEntry(_ entry: ListEntry) -> Bool {
        perform("remove that movie from the list") { try store.removeEntry(entry) }
    }

    /// The lists a shelf title is on.
    func lists(containing title: OwnedTitle) -> [MovieList] {
        lists.filter { list in list.entries.contains { $0.ownedTitle === title } }
    }

    // MARK: - Custom fields

    @discardableResult
    func addCustomField(named name: String, kind: CustomFieldKind, options: [String] = []) -> CustomField? {
        guard !name.trimmed.isEmpty else { return nil }
        var added: CustomField?
        _ = perform("add that field") { added = try store.addCustomField(named: name, kind: kind, options: options) }
        return added
    }

    @discardableResult
    func updateCustomField(_ field: CustomField, name: String, kind: CustomFieldKind, options: [String]) -> Bool {
        guard !name.trimmed.isEmpty else { return false }
        return perform("save that field") { try store.updateCustomField(field, name: name, kind: kind, options: options) }
    }

    @discardableResult
    func reorderCustomFields(_ ordered: [CustomField]) -> Bool {
        perform("reorder your fields") { try store.reorderCustomFields(ordered) }
    }

    @discardableResult
    func deleteCustomField(_ field: CustomField) -> Bool {
        perform("delete that field") { try store.deleteCustomField(field) }
    }

    @discardableResult
    func setCustomValue(_ value: CustomValueDraft, for field: CustomField, on title: OwnedTitle) -> Bool {
        perform("save \(field.name)") { try store.setCustomValue(value, for: field, on: title) }
    }

    /// Filled-in custom fields for a title, in the user's order, e.g. ("Region", "A").
    func customFieldRows(for title: OwnedTitle) -> [(name: String, value: String)] {
        customFields.compactMap { field in
            title.customValue(for: field)?.displayText.map { (field.name, $0) }
        }
    }

    // MARK: - Posters

    /// Uses the user's own image as the poster. Nil goes back to TMDB's or the letter.
    @discardableResult
    func setCustomPoster(_ data: Data?, on title: OwnedTitle) -> Bool {
        perform("save the poster") { try store.setCustomPoster(data, on: title) }
    }

    /// Looks up TMDB posters for titles matched to TMDB that don't have one
    /// yet, a few at a time. Titles TMDB has no poster for are marked, so
    /// they aren't asked about again. Does nothing without a TMDB key.
    func fillMissingPosters(limit: Int = 40) async {
        guard hasOnlineCatalog else { return }
        let missing = titles.filter { $0.catalogID != nil && $0.posterPath == nil && $0.kind == .movie }.prefix(limit)
        for title in missing {
            guard let catalogID = title.catalogID else { continue }
            // An empty path means "asked, and there isn't one". A failed lookup stays nil to try again later.
            guard let path = await posterPath(forCatalogID: catalogID) else { continue }
            _ = perform("save the poster") { try store.setPosterPath(path, on: title) }
        }
    }
}

/// Where poster images come from.
nonisolated enum PosterImage {
    /// TMDB's image server, at a width that suits where the poster is shown.
    static func url(path: String?, width: Width) -> URL? {
        guard let path, !path.isEmpty else { return nil }
        return URL(string: "https://image.tmdb.org/t/p/\(width.rawValue)\(path)")
    }

    enum Width: String {
        /// Shelf tiles and lists.
        case grid = "w342"
        /// The detail screen.
        case detail = "w780"
    }
}
