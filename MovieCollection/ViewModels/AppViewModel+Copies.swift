//
//  AppViewModel+Copies.swift
//  MovieCollection
//
//  Purpose: Adding, changing, and removing a title's copies, and finding a
//  title the user already has before adding it again.
//  Used in: AddTitleViewModel, BarcodeScanViewModel, the import view models,
//  TitleDetailViewModel (the Copies box).
//

import Foundation

extension AppViewModel {
    /// The shelf title a new one would duplicate, if any.
    func duplicate(of movie: Movie) -> DuplicateFinder.Match? {
        DuplicateFinder.find(key: movie.key, title: movie.title, year: movie.year, kind: movie.kind, in: titles)
    }

    func duplicate(key: CatalogKey?, title: String, year: Int?, kind: TitleKind) -> DuplicateFinder.Match? {
        DuplicateFinder.find(key: key, title: title, year: year, kind: kind, in: titles)
    }

    /// Adds another copy of a shelf title. Returns the copy, or nil on failure.
    @discardableResult
    func addCopy(_ draft: CopyDraft, to title: OwnedTitle) -> TitleCopy? {
        var copy: TitleCopy?
        perform("add another copy of \(title.title)") { copy = try store.addCopy(draft, to: title) }
        return copy
    }

    @discardableResult
    func updateCopy(_ copy: any CopyDetails, with draft: CopyDraft) -> Bool {
        perform("save that copy") { try store.updateCopy(copy, with: draft) }
    }

    /// Removes one copy. Returns false if it's the title's only copy (nothing
    /// is removed; ask whether to keep the title in history instead).
    @discardableResult
    func deleteCopy(_ copy: any CopyDetails, of title: OwnedTitle) -> Bool {
        var removed = false
        perform("remove that copy") { removed = try store.deleteCopy(copy, of: title) }
        return removed
    }
}
