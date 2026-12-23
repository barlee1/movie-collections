//
//  Project2Tests.swift
//  MovieCollectionTests
//
//  Purpose: Tests for the Project 2 work: movie notes, browsing by title,
//  genre, actor, and tag, a tag's own titles, editing every field, the iPad
//  split view's routing, iCloud duplicate merging, and TMDB key placeholders.
//

import Foundation
import SwiftData
import SwiftUI
import Testing

@testable import MovieCollection

@Suite("Movie notes")
@MainActor
struct NotesTests {

    @Test("Notes save, show up in search, and survive a spreadsheet round trip")
    func notes() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })

        #expect(appModel.setNotes("  Signed by the director  ", on: apollo))
        #expect(apollo.notes == "Signed by the director")
        #expect(ShelfViewModel.title(apollo, containsText: "signed"))
        #expect(ShelfViewModel.title(apollo, containsText: "lunar"), "Keywords in the overview match too")

        let csv = CollectionExporter.csv(for: appModel.titles)
        #expect(csv.split(separator: "\n").first?.contains(",Notes") == true)
        #expect(csv.contains("Signed by the director"))

        let parsed = SpreadsheetImporter.parse(
            csv: "Title,Year,Format,Notes\nShrek,2001,DVD,Kids' favorite\n", catalog: appModel.catalog, shelf: [])
        #expect(parsed.titles.first?.notes == "Kids' favorite")
        #expect(parsed.titles.first?.otherCells.isEmpty == true, "Notes isn't mistaken for a custom field")
    }
}

@Suite("Browse")
@MainActor
struct BrowseTests {

    @Test("Title sections skip articles and put numbers under #")
    func letters() {
        #expect(BrowseViewModel.sectionLetter(for: "The Matrix") == "M")
        #expect(BrowseViewModel.sectionLetter(for: "A Bug's Life") == "B")
        #expect(BrowseViewModel.sectionLetter(for: "2001: A Space Odyssey") == "#")
    }

    @Test("The shelf groups by letter, genre, and actor, A to Z, with every title counted")
    func grouping() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let sections = BrowseViewModel.letterSections(appModel.titles)
        #expect(sections.map(\.name) == sections.map(\.name).sorted { $0 == "#" || ($1 != "#" && $0 < $1) })
        #expect(sections.reduce(0) { $0 + $1.titles.count } == appModel.titles.count)

        let actors = BrowseViewModel.actors(appModel.titles)
        let hanks = try #require(actors.first { $0.name == "Tom Hanks" })
        #expect(hanks.titles.contains { $0.title == "Apollo 13" })
        #expect(actors.map(\.name) == actors.map(\.name).sorted { $0.localizedStandardCompare($1) == .orderedAscending })

        let genres = BrowseViewModel.genres(appModel.titles)
        let drama = try #require(genres.first { $0.name == "Drama" })
        #expect(drama.titles.allSatisfy { $0.genres.contains("Drama") })
    }

    @Test("The genre and actor lists filter by name")
    func filtering() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let browse = BrowseViewModel(appModel: appModel, mode: .actor)
        browse.query = "hanks"
        #expect(browse.actors.map(\.name) == ["Tom Hanks"])
    }
}

@Suite("A tag's titles")
@MainActor
struct TagTitlesTests {

    @Test("Adding and removing titles from a tag updates both sides")
    func setTitles() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let tag = try #require(appModel.findOrCreateTag(named: "Space"))
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        let other = try #require(appModel.titles.first { $0.title != "Apollo 13" })

        #expect(appModel.setTitles([apollo, other], for: tag))
        #expect(Set(tag.titles.map(\.title)) == [apollo.title, other.title])
        #expect(apollo.tags.contains { $0 === tag })

        #expect(appModel.setTitles([apollo], for: tag))
        #expect(tag.titles.map(\.title) == [apollo.title])
        #expect(!other.tags.contains { $0 === tag })

        #expect(appModel.removeTag(tag, from: apollo))
        #expect(tag.titles.isEmpty)
    }
}

@Suite("Edit every field")
@MainActor
struct EditEverythingTests {

    @Test("Title, type, year, runtime, director, cast, genres, overview, and notes all save")
    func savesInfo() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        let edit = EditTitleViewModel(title: apollo, appModel: appModel)
        #expect(!edit.hasChanges)

        edit.name = " Apollo 13 (Director's Cut) "
        edit.yearText = "1996"
        edit.runtimeText = "150"
        edit.director = "Ron Howard "
        edit.castText = "Tom Hanks\nKevin Bacon\n\n"
        edit.genresText = "Drama, History"
        edit.overview = "Houston, we have a problem."
        edit.notes = "Two-disc set"
        edit.kind = .tvShow
        #expect(edit.hasChanges)
        #expect(edit.save())

        #expect(apollo.title == "Apollo 13 (Director's Cut)")
        #expect(apollo.year == 1996)
        #expect(apollo.runtime == 150)
        #expect(apollo.director == "Ron Howard")
        #expect(apollo.cast == ["Tom Hanks", "Kevin Bacon"])
        #expect(apollo.genres == ["Drama", "History"])
        #expect(apollo.overview == "Houston, we have a problem.")
        #expect(apollo.notes == "Two-disc set")
        #expect(apollo.kind == .tvShow)
        #expect(apollo.filmRating == nil || TitleKind.tvShow.ratingOptions.contains(apollo.filmRating!))
    }

    @Test("A blank title, a bad year, or a bad runtime can't be saved")
    func validation() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        let edit = EditTitleViewModel(title: apollo, appModel: appModel)

        edit.name = "  "
        #expect(!edit.canSave)
        edit.name = "Apollo 13"
        edit.yearText = "19x5"
        #expect(!edit.canSave)
        edit.yearText = ""
        edit.runtimeText = "0"
        #expect(!edit.canSave)
        #expect(!edit.save())
        #expect(apollo.title == "Apollo 13", "Nothing changed")
    }
}

@Suite("iPad split view routing")
@MainActor
struct SplitRoutingTests {

    @Test("On the iPad Shelf, titles open in the detail column and Edit stacks on them")
    func splitDetail() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        let router = AppRouter()
        router.usesSplitDetail = true

        router.push(.browse())
        #expect(router.path(for: .shelf).wrappedValue == [.browse()], "Other screens stay in the shelf column")

        router.push(.titleDetail(apollo.persistentModelID))
        #expect(router.splitDetailTitleID == apollo.persistentModelID)
        router.push(.editTitle(apollo.persistentModelID))
        #expect(router.splitDetailPath.count == 1)

        // Removing the title from Edit pops Edit and the title itself.
        router.pop(2)
        #expect(router.splitDetailTitleID == nil)
        #expect(router.splitDetailPath.isEmpty)
        #expect(router.path(for: .shelf).wrappedValue == [.browse()])
    }

    @Test("Narrowing the window moves the open title onto the Shelf's stack")
    func collapse() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        let router = AppRouter()
        router.usesSplitDetail = true
        router.push(.titleDetail(apollo.persistentModelID))

        router.usesSplitDetail = false
        #expect(router.splitDetailTitleID == nil)
        #expect(router.path(for: .shelf).wrappedValue == [.titleDetail(apollo.persistentModelID)])
    }

    @Test("Other tabs and the iPhone keep pushing as before")
    func phone() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        let router = AppRouter()
        router.push(.titleDetail(apollo.persistentModelID))
        #expect(router.splitDetailTitleID == nil)
        #expect(router.path(for: .shelf).wrappedValue.count == 1)
    }
}

@Suite("iCloud sync")
@MainActor
struct SyncTests {

    @Test("Starter lists, tags, and built-in locations made on two devices merge into one")
    func mergesDuplicates() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let store = appModel.store
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })

        // What a second device's launch would sync in.
        let extraList = MovieList(name: "Want to watch", colorIndex: 0, sortOrder: 9)
        store.context.insert(extraList)
        try store.add(apollo, to: extraList)
        let extraTag = Tag(name: "comfort")
        let tag = try #require(appModel.findOrCreateTag(named: "Comfort"))
        store.context.insert(extraTag)
        apollo.tags.append(extraTag)
        store.context.insert(StorageLocation(name: "Shelf", sortOrder: 0, role: .shelf))
        try store.save()

        #expect(try store.mergeDuplicates())
        let lists = try store.allLists().filter { $0.name == "Want to watch" }
        #expect(lists.count == 1)
        #expect(lists.first?.entries.contains { $0.ownedTitle === apollo } == true, "Entries move to the list that's kept")
        let tags = try store.allTags().filter { $0.name.lowercased() == "comfort" }
        #expect(tags.count == 1)
        #expect(apollo.tags.filter { $0.name.lowercased() == "comfort" }.count == 1)
        #expect(try store.allLocations().filter { $0.role == .shelf }.count == 1)
        _ = tag

        #expect(try !store.mergeDuplicates(), "Nothing left to merge")
    }

    @Test("Every device keeps the same copy: the one with the lowest ID")
    func sameKeeper() {
        let ids = [UUID(), UUID(), UUID()]
        let groups = CollectionStore.duplicateGroups(ids, id: { $0 }, key: { _ in "same" })
        #expect(groups.count == 1)
        #expect(groups.first?.keeper == ids.min { $0.uuidString < $1.uuidString })
        #expect(groups.first?.extras.count == 2)
    }
}

@Suite("Secrets")
@MainActor
struct SecretsTests {

    @Test("Placeholder and empty TMDB keys count as no key")
    func placeholders() {
        #expect(TMDBClient.realValue("YOUR_TMDB_READ_ACCESS_TOKEN") == nil)
        #expect(TMDBClient.realValue("   ") == nil)
        #expect(TMDBClient.realValue(nil) == nil)
        #expect(TMDBClient.realValue(" abc123 ") == "abc123")
    }

    @Test("A key can come from an environment variable")
    func environment() {
        let empty = Bundle(for: BundleMarker.self)
        #expect(TMDBClient.fromBundle(empty, environment: ["TMDB_READ_ACCESS_TOKEN": "real-token"]) != nil)
        #expect(TMDBClient.fromBundle(empty, environment: ["TMDB_READ_ACCESS_TOKEN": "YOUR_TMDB_READ_ACCESS_TOKEN"]) == nil)
    }

    private final class BundleMarker {}
}

@Suite("Physical formats")
@MainActor
struct PhysicalMediaTests {

    @Test("Spreadsheet cells are read as DVD, Blu-ray, VHS, or Other")
    func parsing() {
        #expect(PhysicalMedia.parse("Blu-ray") == .bluRay)
        #expect(PhysicalMedia.parse("4K") == .uhd4K)
        #expect(PhysicalMedia.parse("4K Ultra HD") == .uhd4K)
        #expect(PhysicalMedia.parse("Blu-ray 4K") == .uhd4K)
        #expect(PhysicalMedia.parse("vhs") == .vhs)
        #expect(PhysicalMedia.parse("LaserDisc") == .other)
        #expect(PhysicalMedia.parse("Netflix") == nil)
        #expect(ImportParsing.format("VHS") == .dvd, "VHS is a physical copy")
    }

    @Test("A Blu-ray shows as Blu-ray everywhere and round-trips through a spreadsheet")
    func names() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" && $0.format.isPhysical })
        let edit = EditTitleViewModel(title: apollo, appModel: appModel)
        edit.physicalMedia = .bluRay
        #expect(edit.hasChanges)
        #expect(edit.save())
        #expect(apollo.formatName == "Blu-ray")
        #expect(apollo.locationLabel == "Owned · Blu-ray")
        #expect(ShelfViewModel.title(apollo, containsText: "blu-ray"))
        #expect(CollectionExporter.csv(for: [apollo]).contains(",Blu-ray,"))

        let parsed = SpreadsheetImporter.parse(
            csv: "Title,Year,Format\nShrek,2001,VHS\n", catalog: appModel.catalog, shelf: [])
        let row = try #require(parsed.titles.first)
        #expect(row.format == .dvd)
        #expect(row.physicalMedia == .vhs)
        #expect(SpreadsheetImportViewModel.makeOwnedTitle(from: row).physicalMedia == .vhs)
    }

    @Test("Digital and streaming copies keep their own names")
    func nonPhysical() {
        let title = OwnedTitle(title: "Streamed", format: .streaming, service: .netflix)
        title.physicalMedia = .vhs
        #expect(title.formatName == "Streaming")
        #expect(MediaFormat.dvd.label == "Physical")
    }
}

@Suite("Color contrast")
struct ColorContrastTests {

    /// WCAG relative luminance of a color in light or dark mode.
    private func luminance(_ color: Color, _ style: UIUserInterfaceStyle) -> Double {
        let resolved = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        func linear(_ value: CGFloat) -> Double {
            let v = Double(value)
            return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    private func ratio(_ text: Color, on background: Color, _ style: UIUserInterfaceStyle) -> Double {
        let (a, b) = (luminance(text, style), luminance(background, style))
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    @Test("Profile stat numbers and green tags are readable in light and dark mode", arguments: [UIUserInterfaceStyle.light, .dark])
    func tintSecondaryText(style: UIUserInterfaceStyle) {
        // Normal-size text needs 4.5:1 (WCAG AA); these all clear AAA's 7:1.
        #expect(ratio(Theme.Colors.statNumber, on: Theme.Colors.tintSecondary, style) >= 7)
        #expect(ratio(Theme.Colors.onTintSecondary, on: Theme.Colors.tintSecondary, style) >= 7)
        #expect(ratio(Theme.Colors.text, on: Theme.Colors.tintSecondary, style) >= 7)
    }
}
