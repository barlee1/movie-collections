//
//  SocialTests.swift
//  MovieCollectionTests
//
//  Purpose: Tests for Friends: working out friends and requests from both
//  sides' links, handle rules and invite links, what gets shared (never
//  family), and the view model against the in-memory service.
//

import Foundation
import Testing

@testable import MovieCollection

@Suite("Friend circle")
struct FriendCircleTests {

    private func account(_ id: String, _ name: String) -> SocialAccount {
        SocialAccount(id: id, handle: id.lowercased(), displayName: name, isPublic: false, sharing: .all)
    }

    private func link(_ owner: String, _ other: String, _ state: FriendLinkState) -> FriendLink {
        FriendLink(ownerID: owner, otherID: other, state: state, date: .now)
    }

    @Test("Both sides' links decide friends, requests, and blocks")
    func circle() {
        let accounts = Dictionary(uniqueKeysWithValues: [
            account("sam", "Sam"), account("riley", "Riley"), account("jo", "Jo"),
            account("max", "Max"), account("pat", "Pat"), account("lee", "Lee"),
        ].map { ($0.id, $0) })
        let mine = [
            link("me", "sam", .friend),  // they said yes: friends
            link("me", "jo", .friend),  // no answer yet: outgoing
            link("me", "max", .declined),  // turned down their request
            link("me", "pat", .blocked),
            link("me", "lee", .friend),  // they blocked me
        ]
        let toMe = [
            link("sam", "me", .friend),
            link("riley", "me", .friend),  // asking me: incoming
            link("max", "me", .friend),
            link("pat", "me", .friend),
            link("lee", "me", .blocked),
        ]
        let circle = FriendCircle.make(myLinks: mine, linksToMe: toMe, accounts: accounts)
        #expect(circle.friends.map(\.id) == ["sam"])
        #expect(circle.incomingRequests.map(\.id) == ["riley"])
        #expect(circle.outgoingRequests.map(\.id) == ["jo"])
        #expect(circle.blockedIDs == ["pat"])
    }

    @Test("Removing a friend doesn't bring their old request back")
    func removed() {
        let accounts = ["sam": account("sam", "Sam")]
        let circle = FriendCircle.make(
            myLinks: [link("me", "sam", .removed)], linksToMe: [link("sam", "me", .friend)], accounts: accounts)
        #expect(circle.friends.isEmpty)
        #expect(circle.incomingRequests.isEmpty)
    }
}

@Suite("Handles and invites")
struct SocialHandleTests {

    @Test("Handles are lowercased, lose the @, and follow the rules", arguments: [
        (" @Kylee ", "kylee", true),
        ("ab", "ab", false),
        ("movie_fan_2026", "movie_fan_2026", true),
        ("has space", "has space", false),
        ("émile", "émile", false),
        (String(repeating: "a", count: 21), String(repeating: "a", count: 21), false),
    ])
    func rules(input: String, normalized: String, isValid: Bool) {
        #expect(SocialHandle.normalized(input) == normalized)
        #expect((SocialHandle.problem(with: normalized) == nil) == isValid)
    }

    @Test("Invite links round-trip, and other links are ignored")
    func invites() throws {
        let url = try #require(SocialHandle.inviteURL(for: "kylee"))
        #expect(url.absoluteString == "movielibrary://friend/kylee")
        #expect(SocialHandle.handle(fromInvite: url) == "kylee")
        #expect(SocialHandle.handle(fromInvite: URL(string: "https://example.com/friend/kylee")!) == nil)
        #expect(SocialHandle.handle(fromInvite: URL(string: "movielibrary://friend/no")!) == nil, "Too short to be a handle")
    }
}

@Suite("What gets shared")
@MainActor
struct SharedItemsTests {

    @Test("Reviews, shelf, and watches follow the switches, and family is never shared")
    func followsSwitches() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let up = try #require(appModel.titles.first { $0.title == "Up" })
        let sam = try #require(appModel.addFamilyMember(named: "Sam", age: 8, colorIndex: 0))
        appModel.logWatch(of: up, note: "Movie night", viewers: [sam])
        appModel.setFamilyRating(5, by: sam, title: up)

        let all = SocialViewModel.sharedItems(from: appModel.titles, ownerID: "me", sharing: .all)
        #expect(all.filter { $0.kind == .shelf }.count == 30)
        #expect(all.filter { $0.kind == .review }.count == appModel.reviewedTitles.count)
        #expect(all.contains { $0.kind == .watch && $0.title == "Up" && $0.text == "Movie night" })
        #expect(!all.contains { $0.text?.contains("Sam") == true }, "Who watched isn't shared")
        #expect(Set(all.map(\.id)).count == all.count, "Every item has its own ID")

        // TMDB posters are shared; the user's own poster photo never is.
        appModel.setCustomPoster(Data([1, 2, 3]), on: up)
        up.posterPath = "/up.jpg"
        let withPoster = SocialViewModel.sharedItems(from: appModel.titles, ownerID: "me", sharing: .all)
        #expect(withPoster.filter { $0.title == "Up" }.allSatisfy { $0.posterPath == "/up.jpg" })

        let reviewsOnly = SocialViewModel.sharedItems(
            from: appModel.titles, ownerID: "me", sharing: SocialSharing(reviews: true, shelf: false, watchActivity: false))
        #expect(reviewsOnly.allSatisfy { $0.kind == .review })
    }
}

@Suite("Friends view model")
@MainActor
struct SocialViewModelTests {

    private func makeSocial(service: InMemorySocialService = InMemorySocialService()) throws -> SocialViewModel {
        SocialViewModel(service: service, settings: try TestSupport.freshDefaults(), checksAppleCredential: false)
    }

    @Test("Signing in, picking a handle, then seeing friends, requests, and the feed")
    func setup() async throws {
        let social = try makeSocial()
        #expect(!social.isSignedIn)
        await social.signInForTesting()
        #expect(social.needsHandle)

        #expect(await !social.createAccount(handle: "no", displayName: "Ella"), "Too short")
        #expect(await social.createAccount(handle: "@Ella", displayName: "Ella Lauren"))
        #expect(social.account?.handle == "ella")
        #expect(social.account?.isPublic == false, "Friends only by default")
        #expect(social.account?.shareURL != nil)
        #expect(social.circle.friends.map(\.displayName) == ["Sam Kerr"])
        #expect(social.circle.incomingRequests.map(\.displayName) == ["Riley Park"])
        #expect(!social.feed.isEmpty)
    }

    @Test("Handles must be unique")
    func handleTaken() async throws {
        let social = try makeSocial()
        await social.signInForTesting()
        #expect(await !social.createAccount(handle: "samk", displayName: "Someone"))
        #expect(social.errorMessage == SocialError.handleTaken.errorDescription)
    }

    @Test("Search finds Public accounts; Friends-only ones need an invite")
    func search() async throws {
        let social = try makeSocial()
        await social.signInForTesting()
        _ = await social.createAccount(handle: "ella", displayName: "Ella")
        guard case .found(let jo) = await social.find(handle: "@jo_watches") else {
            Issue.record("Jo's account is Public, so search should find it")
            return
        }
        #expect(jo.displayName == "Jo Diaz")
        // Riley is Friends only but asked to be friends, so she can be found.
        guard case .found = await social.find(handle: "riley") else {
            Issue.record("People who sent a request can be found")
            return
        }
        #expect(await social.find(handle: "ella") == .yourself)
        #expect(await social.find(handle: "nobody_here") == .notFound)
    }

    @Test("Accepting, removing, and blocking update the circle")
    func requests() async throws {
        let social = try makeSocial()
        await social.signInForTesting()
        _ = await social.createAccount(handle: "ella", displayName: "Ella")
        let riley = try #require(social.circle.incomingRequests.first)
        await social.accept(riley)
        #expect(social.isFriend(riley.id))
        #expect(social.circle.incomingRequests.isEmpty)

        let sam = try #require(social.circle.friends.first { $0.handle == "samk" })
        await social.block(sam)
        #expect(!social.isFriend(sam.id))
        #expect(social.circle.blockedIDs.contains(sam.id))
        #expect(!social.feed.contains { $0.ownerID == sam.id }, "Blocked people's items disappear")
    }

    @Test("Deleting the account signs out")
    func delete() async throws {
        let social = try makeSocial()
        await social.signInForTesting()
        _ = await social.createAccount(handle: "ella", displayName: "Ella")
        #expect(await social.deleteAccount() == .deletedButAppleAccessRemains, "No revoker in tests")
        #expect(!social.isSignedIn)
        #expect(social.account == nil)
    }
}
