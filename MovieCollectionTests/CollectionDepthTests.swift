//
//  CollectionDepthTests.swift
//  MovieCollectionTests
//
//  Purpose: Tests for what was built while tests were paused (Milestones 1
//  to 7): watch history, locations and loans with due dates and reminders,
//  tags, family members, shelf sorting, and "Own it instead" links.
//

import Foundation
import Testing

@testable import MovieCollection

@Suite("Watch history")
@MainActor
struct WatchHistoryTests {

    @Test("Logging, editing, and deleting watches updates the count and last watched")
    func logEditDelete() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        let start = apollo.watchCount

        let older = Calendar.current.date(byAdding: .day, value: -30, to: .now)!
        #expect(appModel.logWatch(of: apollo, on: older, note: "First time"))
        #expect(appModel.logWatch(of: apollo, on: .now))
        #expect(apollo.watchCount == start + 2)
        #expect(Calendar.current.isDateInToday(try #require(apollo.lastWatched)))
        #expect(apollo.sortedWatches.first.map { Calendar.current.isDateInToday($0.date) } == true, "Newest first")

        let first = try #require(apollo.watches.first { $0.note == "First time" })
        #expect(appModel.updateWatch(first, date: older, note: "With popcorn"))
        #expect(apollo.watches.contains { $0.note == "With popcorn" })

        #expect(appModel.deleteWatch(first))
        #expect(apollo.watchCount == start + 1)
    }

    @Test("Clearing watches marks a title unwatched")
    func clearing() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        appModel.logWatch(of: apollo)
        #expect(apollo.isWatched)
        #expect(appModel.clearWatches(of: apollo))
        #expect(!apollo.isWatched)
        #expect(apollo.lastWatched == nil)
    }
}

@Suite("Locations and loans")
@MainActor
struct LocationAndLoanTests {

    @Test("DVDs start on the Shelf; loaning records who and when; returning goes back")
    func loanAndReturn() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        let cabinet = try #require(appModel.addLocation(named: "Living room cabinet"))
        let loanedOut = try #require(appModel.location(.loanedOut))

        #expect(appModel.move(apollo, to: cabinet))
        #expect(apollo.storageLocation === cabinet)

        let due = Calendar.current.date(byAdding: .day, value: 14, to: .now)!
        #expect(appModel.move(apollo, to: loanedOut, loanedTo: "Sam", dueBack: due))
        #expect(apollo.isLoanedOut)
        #expect(apollo.loanedTo == "Sam")
        #expect(apollo.loanDueOn != nil)
        #expect(!apollo.isLoanOverdue)
        #expect(appModel.loanedOutTitles.contains { $0 === apollo })

        #expect(appModel.markReturned(apollo))
        #expect(apollo.storageLocation === cabinet, "Back where it was before the loan")
        #expect(apollo.loanedTo == nil)
        #expect(apollo.loanDueOn == nil)
    }

    @Test("A loan past its due date is overdue")
    func overdue() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        let lastWeek = Calendar.current.date(byAdding: .day, value: -7, to: .now)!
        let loanedOut = try #require(appModel.location(.loanedOut))
        appModel.move(apollo, to: loanedOut, loanedTo: "Riley", on: lastWeek, dueBack: Calendar.current.date(byAdding: .day, value: -1, to: .now))
        #expect(apollo.isLoanOverdue)
    }

    @Test("Deleting a location moves its discs back to the Shelf")
    func deleteLocation() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        let attic = try #require(appModel.addLocation(named: "Attic"))
        appModel.move(apollo, to: attic)
        #expect(appModel.deleteLocation(attic))
        #expect(apollo.storageLocation?.role == .shelf)
    }

    @Test("Reminders fire at 9 AM on the due day, only for future loans with a date")
    func reminders() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        let loanedOut = try #require(appModel.location(.loanedOut))
        let due = Calendar.current.date(byAdding: .day, value: 3, to: .now)!
        appModel.move(apollo, to: loanedOut, loanedTo: "Sam", dueBack: due)

        let reminders = LoanReminder.reminders(for: appModel.titles)
        let reminder = try #require(reminders.first)
        #expect(reminders.count == 1)
        #expect(reminder.title == "Ask Sam for Apollo 13 back")
        #expect(Calendar.current.component(.hour, from: reminder.fireDate) == LoanReminder.hour)
        #expect(Calendar.current.isDate(reminder.fireDate, inSameDayAs: due))

        appModel.markReturned(apollo)
        #expect(LoanReminder.reminders(for: appModel.titles).isEmpty)
    }
}

@Suite("Tags")
@MainActor
struct TagTests {

    @Test("Tag names are unique ignoring capitals")
    func uniqueNames() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let first = try #require(appModel.findOrCreateTag(named: "Date night"))
        let second = try #require(appModel.findOrCreateTag(named: "date NIGHT"))
        #expect(first === second)
        #expect(appModel.tags.count == 1)
    }

    @Test("Merging moves titles to the other tag; deleting leaves the titles")
    func mergeAndDelete() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        let up = try #require(appModel.titles.first { $0.title == "Up" })
        let space = try #require(appModel.findOrCreateTag(named: "Space"))
        let cozy = try #require(appModel.findOrCreateTag(named: "Cozy"))
        appModel.setTags([space], on: apollo)
        appModel.setTags([cozy], on: up)

        #expect(appModel.mergeTag(space, into: cozy))
        #expect(apollo.tags.map(\.name) == ["Cozy"])
        #expect(appModel.tags.count == 1)

        #expect(appModel.deleteTag(cozy))
        #expect(apollo.tags.isEmpty)
        #expect(appModel.titles.count == 30)
    }

    @Test("Shelf search finds tags, and a Tag token narrows to them")
    func shelfTagSearch() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        let tag = try #require(appModel.findOrCreateTag(named: "Space"))
        appModel.setTags([tag], on: apollo)

        let shelf = ShelfViewModel(appModel: appModel)
        shelf.query = "spa"
        #expect(shelf.suggestions.first == ShelfSearchToken(kind: .tag, value: "Space"))
        shelf.query = ""
        shelf.tokens = [ShelfSearchToken(kind: .tag, value: "Space")]
        #expect(shelf.visibleTitles.map(\.title) == ["Apollo 13"])
    }
}

@Suite("Family")
@MainActor
struct FamilyTests {

    @Test("Seen marks, ratings, and watches with them all count as seen")
    func seen() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        let up = try #require(appModel.titles.first { $0.title == "Up" })
        let megamind = try #require(appModel.titles.first { $0.title == "Megamind" })
        let sam = try #require(appModel.addFamilyMember(named: "Sam", age: 8, colorIndex: 0))
        let riley = try #require(appModel.addFamilyMember(named: "Riley", age: 14, colorIndex: 1))

        #expect(appModel.setSeen(true, by: sam, title: apollo))
        #expect(appModel.setFamilyRating(4.5, by: riley, title: up))
        #expect(appModel.logWatch(of: megamind, viewers: [sam, riley]))

        #expect(apollo.hasBeenSeen(by: sam))
        #expect(!apollo.hasBeenSeen(by: riley))
        #expect(up.hasBeenSeen(by: riley), "Rating something marks it seen")
        #expect(megamind.hasBeenSeen(by: sam) && megamind.hasBeenSeen(by: riley))
        // You're listed first with your family, and haven't logged a watch of Apollo 13.
        #expect(appModel.names(notSeen: apollo) == ["Ella Lauren", "Riley"])
    }

    @Test("The shelf's Not seen by hides titles any picked member has seen")
    func notSeenByFilter() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        let sam = try #require(appModel.addFamilyMember(named: "Sam", age: 8, colorIndex: 0))
        appModel.setSeen(true, by: sam, title: apollo)

        let shelf = ShelfViewModel(appModel: appModel)
        shelf.filters.notSeenByIDs = [sam.id]
        #expect(shelf.visibleTitles.count == 29)
        #expect(!shelf.visibleTitles.contains { $0 === apollo })
    }

    @Test("Ages suggest film ratings for the youngest viewer on Tonight")
    func ageSuggestions() async throws {
        #expect(FamilyAgeGuide.allowedRatings(forAge: 8) == [.g, .pg, .tvY, .tvG, .tvPG])
        #expect(FamilyAgeGuide.allowedRatings(forAge: 14)?.contains(.pg13) == true)
        #expect(FamilyAgeGuide.allowedRatings(forAge: 17) == nil, "Adults get no limit")

        let appModel = try await TestSupport.makeAppModel()
        let sam = try #require(appModel.addFamilyMember(named: "Sam", age: 8, colorIndex: 0))
        let riley = try #require(appModel.addFamilyMember(named: "Riley", age: 14, colorIndex: 1))
        let tonight = TonightViewModel(appModel: appModel)
        tonight.seen = .anything
        tonight.viewerIDs = [sam.id, riley.id]
        #expect(tonight.ageSuggestionLabel == "G and PG for Sam (8)")
        #expect(!tonight.matches.isEmpty)
        #expect(tonight.matches.allSatisfy { title in title.filmRating.map { [.g, .pg, .tvY, .tvG, .tvPG].contains($0) } ?? false })

        appModel.suggestsRatingsFromAges = false
        #expect(tonight.ageSuggestion == nil)
    }

    @Test("Removing a member removes their ratings but keeps the watches")
    func removing() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let up = try #require(appModel.titles.first { $0.title == "Up" })
        let sam = try #require(appModel.addFamilyMember(named: "Sam", age: 8, colorIndex: 0))
        appModel.setFamilyRating(5, by: sam, title: up)
        appModel.logWatch(of: up, viewers: [sam])
        let watches = up.watchCount

        #expect(appModel.deleteFamilyMember(sam))
        #expect(appModel.familyMembers.isEmpty)
        #expect(up.familyRatings.isEmpty)
        #expect(up.watchCount == watches)
    }
}

@Suite("Shelf sorting")
@MainActor
struct ShelfSortingTests {

    @Test("A to Z ignores The, A, and An")
    func aToZ() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let sorted = ShelfViewModel.sorted(appModel.titles, by: .aToZ).map(\.title)
        let lakeHouse = try #require(sorted.firstIndex(of: "The Lake House"))
        let matrix = try #require(sorted.firstIndex(of: "The Matrix"))
        let megamind = try #require(sorted.firstIndex(of: "Megamind"))
        #expect(lakeHouse < matrix && matrix < megamind, "Lake, Matrix, Megamind")
    }

    @Test("Last watched puts never-watched first, then the longest since watching")
    func lastWatched() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let sorted = ShelfViewModel.sorted(appModel.titles, by: .lastWatched)
        let firstWatched = try #require(sorted.firstIndex { $0.isWatched })
        #expect(sorted[..<firstWatched].allSatisfy { !$0.isWatched })
        let dates = sorted[firstWatched...].compactMap(\.lastWatched)
        #expect(dates == dates.sorted())
    }

    @Test("Your rating puts the highest stars first")
    func byRating() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let sorted = ShelfViewModel.sorted(appModel.titles, by: .yourRating)
        #expect(sorted.first?.review != nil)
        let ratings = sorted.compactMap { $0.review?.rating }
        #expect(ratings == ratings.sorted(by: >))
    }
}

@Suite("Own it instead")
struct OwnItInsteadTests {

    @Test("eBay searches for the disc by title and year")
    func eBay() throws {
        let url = try #require(OwnItLinks.eBayURL(title: "Inception", year: 2010))
        #expect(url.host() == "www.ebay.com")
        #expect(url.absoluteString.contains("Inception"))
        #expect(url.absoluteString.contains("2010"))
    }

    @Test("Without where-to-buy data there are still store searches")
    func fallbacks() {
        let stores = OwnItLinks.fallbackStores(title: "Inception", year: 2010)
        #expect(!stores.isEmpty)
        #expect(stores.allSatisfy { $0.url.scheme == "https" })
    }
}
