//
//  BrowseViewModel.swift
//  MovieCollection
//
//  Purpose: Groups the shelf for the Browse screen: A to Z by title (with
//  "The" and "A" skipped, like a video store), by genre, by actor, and by
//  tag, each with how many titles it has.
//  Used in: BrowseView, BrowseGroupView.
//

import Foundation
import Observation

/// The ways to browse the shelf.
enum BrowseMode: String, CaseIterable, Identifiable, Hashable {
    case title = "Title"
    case genre = "Genre"
    case actor = "Actor"
    case tag = "Tag"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .title: "textformat"
        case .genre: "theatermasks"
        case .actor: "person"
        case .tag: "tag"
        }
    }
}

/// One group of titles: a letter, a genre, an actor, or a tag.
struct BrowseGroup: Identifiable {
    let name: String
    let titles: [OwnedTitle]
    var id: String { name }
}

@Observable
final class BrowseViewModel {
    let appModel: AppViewModel
    var mode: BrowseMode = .title
    /// Filters the genre and actor lists, e.g. "han" finds Tom Hanks.
    var query = ""

    init(appModel: AppViewModel, mode: BrowseMode = .title) {
        self.appModel = appModel
        self.mode = mode
    }

    var letterSections: [BrowseGroup] { Self.letterSections(appModel.titles) }
    var genres: [BrowseGroup] { Self.filter(Self.genres(appModel.titles), by: query) }
    var actors: [BrowseGroup] { Self.filter(Self.actors(appModel.titles), by: query) }

    /// Each tag with its titles, A to Z, including tags no title has yet.
    var tags: [(tag: Tag, count: Int)] {
        appModel.tags
            .filter { query.trimmed.isEmpty || $0.name.localizedStandardContains(query.trimmed) }
            .map { ($0, $0.titles.count) }
    }

    // MARK: - Grouping

    /// Titles A to Z in sections by first letter. Numbers and symbols go under "#".
    static func letterSections(_ titles: [OwnedTitle]) -> [BrowseGroup] {
        let sorted = ShelfViewModel.sorted(titles, by: .aToZ)
        var sections: [BrowseGroup] = []
        for title in sorted {
            let letter = sectionLetter(for: title.title)
            if let last = sections.last, last.name == letter {
                sections[sections.count - 1] = BrowseGroup(name: letter, titles: last.titles + [title])
            } else {
                sections.append(BrowseGroup(name: letter, titles: [title]))
            }
        }
        return sections
    }

    /// "The Matrix" → "M", "2001: A Space Odyssey" → "#".
    static func sectionLetter(for title: String) -> String {
        let letter = TitleDisplay.posterLetter(for: title)
        return letter.first?.isLetter == true ? letter : "#"
    }

    /// Each genre with its titles, A to Z.
    static func genres(_ titles: [OwnedTitle]) -> [BrowseGroup] {
        grouped(titles) { $0.genres }
    }

    /// Each actor with their titles, A to Z by name.
    static func actors(_ titles: [OwnedTitle]) -> [BrowseGroup] {
        grouped(titles) { $0.cast }
    }

    /// Groups titles under every name they have, ignoring blanks and repeats.
    private static func grouped(_ titles: [OwnedTitle], names: (OwnedTitle) -> [String]) -> [BrowseGroup] {
        var byName: [String: [OwnedTitle]] = [:]
        for title in titles {
            for name in Set(names(title).map(\.trimmed)) where !name.isEmpty {
                byName[name, default: []].append(title)
            }
        }
        return byName
            .map { BrowseGroup(name: $0.key, titles: ShelfViewModel.sorted($0.value, by: .aToZ)) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private static func filter(_ groups: [BrowseGroup], by query: String) -> [BrowseGroup] {
        let search = query.trimmed
        guard !search.isEmpty else { return groups }
        return groups.filter { $0.name.localizedStandardContains(search) }
    }
}
