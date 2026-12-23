//
//  DuplicateFinder.swift
//  MovieCollection
//
//  Purpose: Finds a title the user already has on the shelf before another
//  is added: the same TMDB title (kind plus ID), or for hand-typed titles,
//  the same title and year as written (TitleMatcher). Used to offer "Add
//  another copy" instead of making a second record.
//  Used in: AddTitleViewModel, BarcodeScanViewModel, SpreadsheetImportViewModel.
//

import Foundation

nonisolated enum DuplicateFinder {
    /// How sure the match is: the same TMDB title, or just a matching name.
    enum Certainty: Equatable {
        case sameCatalogTitle
        case sameName
    }

    struct Match {
        let title: OwnedTitle
        let certainty: Certainty
    }

    /// The shelf title that is this one, if any. TMDB matches win; a name
    /// match only counts when the shelf title isn't matched to a different
    /// TMDB title, and the kinds agree.
    @MainActor
    static func find(
        key: CatalogKey?, title: String, year: Int?, kind: TitleKind, in shelf: [OwnedTitle]
    ) -> Match? {
        if let key, let found = shelf.first(where: { $0.matches(key) }) {
            return Match(title: found, certainty: .sameCatalogTitle)
        }
        let named = shelf.first { candidate in
            candidate.kind == kind
                && (key == nil || candidate.catalogKey == nil)
                && TitleMatcher.isSameTitle(candidate.title, year: candidate.year, as: title, year: year)
        }
        return named.map { Match(title: $0, certainty: .sameName) }
    }

    /// "You already have Inception" or "Looks like you already have Inception".
    @MainActor
    static func heading(for match: Match) -> String {
        switch match.certainty {
        case .sameCatalogTitle: "You already have \(match.title.title)"
        case .sameName: "Looks like you already have \(match.title.title)"
        }
    }

    /// "DVD · Living room", or "DVD + Digital" for several copies.
    @MainActor
    static func detail(for title: OwnedTitle) -> String {
        guard !title.hasSeveralCopies else { return title.copySummary }
        return [title.formatName, title.storageLocation?.name].compactMap { $0 }.joined(separator: " · ")
    }
}
