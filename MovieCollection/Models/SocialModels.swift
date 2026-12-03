//
//  SocialModels.swift
//  MovieCollection
//
//  Purpose: The shapes of Social data: a friends account (@handle, who can
//  find you, what you share), the link one person keeps to another
//  (request, friends, declined, removed, blocked), and the reviews,
//  watches, and shelf titles friends see in the feed.
//  Used in: SocialService, CloudKitSocialService, SocialViewModel, FriendsView.
//

import Foundation

/// Someone's friends account, as anyone using the app can see it.
nonisolated struct SocialAccount: Identifiable, Hashable, Sendable {
    /// Stable for the person's iCloud account, e.g. "Account_ab12…".
    let id: String
    var handle: String
    var displayName: String
    /// Public accounts show up in @handle search. Friends only is the default.
    /// Either way, only friends can see what's shared.
    var isPublic: Bool
    var sharing: SocialSharing
    /// The link to this person's shared zone in iCloud. Only people they've
    /// added as friends can open it, so it's safe for others to see.
    var shareURL: URL? = nil

    /// Up to two initials for the avatar, e.g. "SK".
    var initials: String {
        let letters = displayName.split(separator: " ").prefix(2).compactMap(\.first)
        return letters.isEmpty ? "?" : String(letters).uppercased()
    }
}

/// What the user lets their friends see. Each is its own switch in Settings › Account.
nonisolated struct SocialSharing: Hashable, Codable, Sendable {
    var reviews = true
    var shelf = true
    var watchActivity = true

    static let all = SocialSharing()
}

/// The state of the link one person keeps to another. Two people are
/// friends when both links say `.friend`. Each person only ever writes
/// their own link, since CloudKit lets only a record's creator change it.
nonisolated enum FriendLinkState: String, Sendable {
    /// Sent a friend request, or accepted one.
    case friend
    /// Turned down the other person's request.
    case declined
    /// Unfriended them. Their old request doesn't come back as new.
    case removed
    /// Blocked them: no requests, no feed, and hidden from them.
    case blocked
}

/// One person's link to another.
nonisolated struct FriendLink: Hashable, Sendable {
    let ownerID: String
    let otherID: String
    var state: FriendLinkState
    var date: Date
}

/// Where the user stands with everyone they're connected to, worked out
/// from both sides' links.
nonisolated struct FriendCircle: Sendable {
    var friends: [SocialAccount] = []
    /// People asking to be friends who haven't been answered yet.
    var incomingRequests: [SocialAccount] = []
    /// People the user asked who haven't answered yet.
    var outgoingRequests: [SocialAccount] = []
    var blockedIDs: Set<String> = []

    /// Works out friends and requests from the user's own links and
    /// everyone else's links to the user.
    static func make(
        myLinks: [FriendLink],
        linksToMe: [FriendLink],
        accounts: [String: SocialAccount]
    ) -> FriendCircle {
        let mine = Dictionary(myLinks.map { ($0.otherID, $0) }, uniquingKeysWith: { $0.date > $1.date ? $0 : $1 })
        let theirs = Dictionary(linksToMe.map { ($0.ownerID, $0) }, uniquingKeysWith: { $0.date > $1.date ? $0 : $1 })
        var circle = FriendCircle()
        circle.blockedIDs = Set(mine.values.filter { $0.state == .blocked }.map(\.otherID))
        // Anyone who blocked the user disappears from their lists too.
        let blockedMe = Set(theirs.values.filter { $0.state == .blocked }.map(\.ownerID))

        for (otherID, link) in mine where link.state == .friend && !blockedMe.contains(otherID) {
            guard let account = accounts[otherID] else { continue }
            if theirs[otherID]?.state == .friend {
                circle.friends.append(account)
            } else if theirs[otherID] == nil {
                circle.outgoingRequests.append(account)
            }
        }
        for (ownerID, link) in theirs where link.state == .friend && mine[ownerID] == nil {
            guard let account = accounts[ownerID] else { continue }
            circle.incomingRequests.append(account)
        }
        let byName: (SocialAccount, SocialAccount) -> Bool = {
            $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
        }
        circle.friends.sort(by: byName)
        circle.incomingRequests.sort(by: byName)
        circle.outgoingRequests.sort(by: byName)
        return circle
    }
}

/// One thing a friend shared, as shown in the Friends feed.
nonisolated struct FeedItem: Identifiable, Hashable, Sendable {
    nonisolated enum Kind: String, Sendable {
        case review
        case watch
        case shelf
    }

    /// Stable for this item, so republishing updates it instead of adding a copy.
    let id: String
    let ownerID: String
    let kind: Kind
    let title: String
    let year: Int?
    let date: Date
    /// Reviews only: 0.5 to 5 stars.
    var rating: Double?
    /// Reviews: the text. Watches: the note, if any.
    var text: String?
    /// Shelf titles only: DVD, Digital, or Streaming.
    var format: MediaFormat?
    /// TMDB's poster path. The user's own poster photos are never shared.
    var posterPath: String? = nil

    /// e.g. "Inception (2010)"
    var titleWithYear: String { year.map { "\(title) (\($0))" } ?? title }
}

/// Handle rules: 3 to 20 lowercase letters, numbers, or underscores.
nonisolated enum SocialHandle {
    static let lengthRange = 3...20

    /// Lowercases and drops a leading "@" and spaces, e.g. " @Kylee " → "kylee".
    static func normalized(_ text: String) -> String {
        var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if cleaned.hasPrefix("@") { cleaned.removeFirst() }
        return cleaned
    }

    /// Why a handle can't be used, or nil when it's fine.
    static func problem(with handle: String) -> String? {
        if !lengthRange.contains(handle.count) {
            return "Use \(lengthRange.lowerBound) to \(lengthRange.upperBound) characters."
        }
        let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789_")
        if !handle.allSatisfy(allowed.contains) {
            return "Use only letters, numbers, and underscores."
        }
        return nil
    }

    /// The invite link a friend can tap to open the app on your profile,
    /// e.g. "movielibrary://friend/kylee".
    static func inviteURL(for handle: String) -> URL? {
        URL(string: "\(inviteScheme)://friend/\(handle)")
    }

    /// The handle in an invite link, or nil if the link isn't one.
    static func handle(fromInvite url: URL) -> String? {
        guard url.scheme == inviteScheme, url.host() == "friend" else { return nil }
        let handle = normalized(url.lastPathComponent)
        return problem(with: handle) == nil ? handle : nil
    }

    static let inviteScheme = "movielibrary"
}
