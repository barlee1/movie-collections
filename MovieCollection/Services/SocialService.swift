//
//  SocialService.swift
//  MovieCollection
//
//  Purpose: Where Social data lives. The app talks to this protocol;
//  CloudKitSocialService is the real one, and InMemorySocialService backs
//  previews and UI tests with a few sample friends.
//  Used in: SocialViewModel.
//

import Foundation

nonisolated protocol SocialService: Sendable {
    /// The account ID for this iCloud user. Throws `SocialError.noICloud`
    /// when the device isn't signed in to iCloud.
    func currentAccountID() async throws -> String
    func account(id: String) async throws -> SocialAccount?
    /// Accounts by ID. Missing or deleted ones are left out.
    func accounts(ids: [String]) async throws -> [String: SocialAccount]
    /// The account that owns a handle, whether it's public or not.
    func account(forHandle handle: String) async throws -> SocialAccount?
    /// Claims the handle and saves the account. Throws `SocialError.handleTaken`
    /// when someone else already has the handle.
    func createAccount(_ account: SocialAccount) async throws
    /// Saves the name, Public or Friends only, and sharing switches.
    func updateAccount(_ account: SocialAccount) async throws
    /// The user's own links to other people.
    func links(from accountID: String) async throws -> [FriendLink]
    /// Everyone else's links to the user.
    func links(to accountID: String) async throws -> [FriendLink]
    func saveLink(_ link: FriendLink) async throws
    /// Makes sure the user has a private zone shared only with friends, and
    /// returns the account with that share's link filled in.
    func prepareSharing(for account: SocialAccount) async throws -> SocialAccount
    /// Gives exactly these friends read-only access to the user's shared
    /// items, and takes it away from everyone else.
    func syncShareParticipants(friendIDs: [String]) async throws
    /// Accepts friends' shares this user was added to, so their items can be read.
    func joinShares(of friends: [SocialAccount]) async throws
    /// What these friends shared, newest first. Only shares the user was
    /// added to can be read.
    func feed(friendIDs: [String]) async throws -> [FeedItem]
    /// Makes the user's shared items exactly `items`: new ones are added,
    /// changed ones updated, and anything no longer shared is removed.
    func publish(_ items: [FeedItem], ownerID: String) async throws
    /// Removes the account, handle, links, and everything shared.
    func deleteAccount(_ account: SocialAccount) async throws
}

nonisolated enum SocialError: LocalizedError, Equatable {
    case noICloud
    case handleTaken
    case notFound

    var errorDescription: String? {
        switch self {
        case .noICloud:
            "Sign in to iCloud in the Settings app to use Friends. Movie Library keeps your friends account in iCloud."
        case .handleTaken:
            "That handle is taken. Try another one."
        case .notFound:
            "No one has that handle."
        }
    }
}

// MARK: - In memory

/// Social data kept in memory, for previews and UI tests. Starts with a few
/// sample friends who have shared reviews, so the Friends screen has
/// something to show.
actor InMemorySocialService: SocialService {
    private let myID: String
    private var accounts: [String: SocialAccount] = [:]
    private var handles: [String: String] = [:]
    private var links: [String: FriendLink] = [:]
    private var items: [String: [FeedItem]] = [:]

    init(myID: String = "Account_me", withSampleFriends: Bool = true) {
        self.myID = myID
        guard withSampleFriends else { return }
        let samples = [
            SocialAccount(id: "Account_sam", handle: "samk", displayName: "Sam Kerr", isPublic: true, sharing: .all),
            SocialAccount(id: "Account_riley", handle: "riley", displayName: "Riley Park", isPublic: false, sharing: .all),
            SocialAccount(id: "Account_jo", handle: "jo_watches", displayName: "Jo Diaz", isPublic: true, sharing: .all),
        ]
        for account in samples {
            accounts[account.id] = account
            handles[account.handle] = account.id
        }
        let day: TimeInterval = 86_400
        // Sam is a friend, Riley asked to be friends, and Jo is someone to find.
        links["Account_sam>\(myID)"] = FriendLink(ownerID: "Account_sam", otherID: myID, state: .friend, date: .now)
        links["\(myID)>Account_sam"] = FriendLink(ownerID: myID, otherID: "Account_sam", state: .friend, date: .now)
        links["Account_riley>\(myID)"] = FriendLink(ownerID: "Account_riley", otherID: myID, state: .friend, date: .now)
        items["Account_sam"] = [
            FeedItem(
                id: "review-inception", ownerID: "Account_sam", kind: .review, title: "Inception", year: 2010,
                date: .now.addingTimeInterval(-day), rating: 4.5,
                text: "Still the best heist movie. The hallway fight holds up.",
                posterPath: "/oYuLEt3zVCKq57qu2F8dT7NIa6f.jpg"),
            FeedItem(
                id: "watch-paddington", ownerID: "Account_sam", kind: .watch, title: "Paddington 2", year: 2017,
                date: .now.addingTimeInterval(-2 * day), text: "Family movie night"),
            FeedItem(
                id: "shelf-arrival", ownerID: "Account_sam", kind: .shelf, title: "Arrival", year: 2016,
                date: .now.addingTimeInterval(-4 * day), format: .dvd),
        ]
    }

    func currentAccountID() async throws -> String { myID }

    func account(id: String) async throws -> SocialAccount? { accounts[id] }

    func accounts(ids: [String]) async throws -> [String: SocialAccount] {
        accounts.filter { ids.contains($0.key) }
    }

    func account(forHandle handle: String) async throws -> SocialAccount? {
        handles[handle].flatMap { accounts[$0] }
    }

    func createAccount(_ account: SocialAccount) async throws {
        if let owner = handles[account.handle], owner != account.id { throw SocialError.handleTaken }
        handles[account.handle] = account.id
        accounts[account.id] = account
    }

    func updateAccount(_ account: SocialAccount) async throws {
        accounts[account.id] = account
    }

    func links(from accountID: String) async throws -> [FriendLink] {
        links.values.filter { $0.ownerID == accountID }
    }

    func links(to accountID: String) async throws -> [FriendLink] {
        links.values.filter { $0.otherID == accountID }
    }

    func saveLink(_ link: FriendLink) async throws {
        links["\(link.ownerID)>\(link.otherID)"] = link
    }

    func prepareSharing(for account: SocialAccount) async throws -> SocialAccount {
        var updated = account
        updated.shareURL = URL(string: "https://www.icloud.com/share/preview-\(account.handle)")
        accounts[account.id] = updated
        return updated
    }

    func syncShareParticipants(friendIDs: [String]) async throws {}

    func joinShares(of friends: [SocialAccount]) async throws {}

    func feed(friendIDs: [String]) async throws -> [FeedItem] {
        friendIDs.flatMap { items[$0] ?? [] }.sorted { $0.date > $1.date }
    }

    func publish(_ newItems: [FeedItem], ownerID: String) async throws {
        items[ownerID] = newItems
    }

    func deleteAccount(_ account: SocialAccount) async throws {
        accounts[account.id] = nil
        handles[account.handle] = nil
        links = links.filter { $0.value.ownerID != account.id }
        items[account.id] = nil
    }
}
