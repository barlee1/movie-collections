//
//  SocialViewModel.swift
//  MovieCollection
//
//  Purpose: Friends, from signing in with Apple to the feed. Holds the
//  user's friends account (@handle, Public or Friends only, what they
//  share), their friends and requests, and what friends shared. Publishes
//  the user's own reviews, watches, and shelf whenever the shelf changes,
//  following their sharing switches. Family data is never shared.
//  Used in: MovieCollectionApp (injected into the environment), FriendsView,
//  SettingsView, ContentView (publishing and invite links).
//

import AuthenticationServices
import Foundation
import Observation

@Observable
final class SocialViewModel {

    /// The user's friends account, once they've signed in with Apple and picked a handle.
    private(set) var account: SocialAccount?
    private(set) var circle = FriendCircle()
    /// What friends shared, newest first.
    private(set) var feed: [FeedItem] = []
    private(set) var isLoading = false
    /// True after the first load, so screens don't flash "no friends yet".
    private(set) var hasLoaded = false
    var errorMessage: String?
    /// A handle from an invite link, waiting for the Friends screen to show it.
    var pendingInviteHandle: String?

    /// The Sign in with Apple user, saved so the session survives relaunches.
    private(set) var appleUserID: String? {
        didSet { settings.set(appleUserID, forKey: Self.appleUserKey) }
    }

    @ObservationIgnored private let service: any SocialService
    /// Revokes Sign in with Apple when the account is deleted. Nil until the
    /// revoke function is deployed, and in previews and UI tests.
    @ObservationIgnored private let appleRevoker: (any AppleSignInRevoking)?
    @ObservationIgnored private let settings: UserDefaults
    /// Whether to check that the Apple ID sign-in is still valid. Off for
    /// previews and UI tests.
    @ObservationIgnored private let checksAppleCredential: Bool
    @ObservationIgnored private var accountID: String?
    /// The items last sent, so an unchanged shelf isn't sent again.
    @ObservationIgnored private var lastPublished: [FeedItem]?

    static let appleUserKey = "socialAppleUserID"
    /// The most watches shared, newest first.
    static let sharedWatchLimit = 100

    init(
        service: any SocialService,
        settings: UserDefaults = .standard,
        checksAppleCredential: Bool = true,
        appleRevoker: (any AppleSignInRevoking)? = nil
    ) {
        self.service = service
        self.appleRevoker = appleRevoker
        self.settings = settings
        self.checksAppleCredential = checksAppleCredential
        appleUserID = settings.string(forKey: Self.appleUserKey)
    }

    // MARK: - State

    /// Signed in with Apple (an account may still need a handle).
    var isSignedIn: Bool { appleUserID != nil }
    /// Signed in with Apple but no handle yet.
    var needsHandle: Bool { isSignedIn && hasLoaded && account == nil }
    var isReady: Bool { account != nil }

    /// A friend or anyone else the user is connected to, by account ID.
    func person(_ id: String) -> SocialAccount? {
        circle.friends.first { $0.id == id }
    }

    func isFriend(_ id: String) -> Bool { circle.friends.contains { $0.id == id } }
    func hasRequested(_ id: String) -> Bool { circle.outgoingRequests.contains { $0.id == id } }
    func hasRequestFrom(_ id: String) -> Bool { circle.incomingRequests.contains { $0.id == id } }

    // MARK: - Signing in

    /// The scopes Sign in with Apple asks for. Only the name, to suggest one.
    func configure(_ request: ASAuthorizationAppleIDRequest) {
        request.requestedScopes = [.fullName]
    }

    /// Finishes Sign in with Apple, then loads (or starts setting up) the account.
    func completeAppleSignIn(_ result: Result<ASAuthorization, any Error>) async {
        switch result {
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else { return }
            appleUserID = credential.user
            await load()
        case .failure(let error):
            // Closing the sheet isn't a problem worth an alert.
            if (error as? ASAuthorizationError)?.code != .canceled {
                errorMessage = "Couldn't sign in with Apple: \(error.localizedDescription)"
            }
        }
    }

    /// For previews and UI tests: signs in without the Apple sheet.
    func signInForTesting() async {
        appleUserID = "testing"
        await load()
    }

    /// Checks the Apple sign-in is still valid, then loads the account. Called at launch.
    func start() async {
        guard let appleUserID else {
            hasLoaded = true
            return
        }
        if checksAppleCredential {
            let state = try? await ASAuthorizationAppleIDProvider().credentialState(forUserID: appleUserID)
            // Signed out in iOS Settings, or the app's access was removed.
            if state == .revoked || state == .notFound {
                signOut()
                return
            }
        }
        await load()
    }

    /// Finds the user's account for this iCloud user, then refreshes friends and the feed.
    func load() async {
        isLoading = true
        defer {
            isLoading = false
            hasLoaded = true
        }
        do {
            let id = try await service.currentAccountID()
            accountID = id
            account = try await service.account(id: id)
            if let current = account, current.shareURL == nil {
                // Accounts from before shared zones existed, or a setup cut short.
                account = try await service.prepareSharing(for: current)
            }
            if account != nil { try await refreshCircleAndFeed() }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Claims a handle and creates the account, Friends only and sharing everything.
    /// Returns false (with `errorMessage` set) if it couldn't.
    func createAccount(handle rawHandle: String, displayName: String) async -> Bool {
        let handle = SocialHandle.normalized(rawHandle)
        if let problem = SocialHandle.problem(with: handle) {
            errorMessage = problem
            return false
        }
        do {
            var id = accountID
            if id == nil { id = try await service.currentAccountID() }
            guard let id else { return false }
            accountID = id
            let newAccount = SocialAccount(
                id: id, handle: handle, displayName: displayName.trimmed, isPublic: false, sharing: .all)
            try await service.createAccount(newAccount)
            account = try await service.prepareSharing(for: newAccount)
            try await refreshCircleAndFeed()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// Leaves Friends on this phone. The account stays, so signing in again picks it up.
    func signOut() {
        appleUserID = nil
        accountID = nil
        account = nil
        circle = FriendCircle()
        feed = []
        lastPublished = nil
        hasLoaded = true
    }

    enum DeletionResult: Equatable {
        /// Everything is deleted and Sign in with Apple is revoked.
        case deleted
        /// Everything is deleted, but Sign in with Apple couldn't be revoked
        /// here, so the person should remove it in their Apple Account settings.
        case deletedButAppleAccessRemains
    }

    /// Confirms with Apple and revokes Sign in with Apple, then deletes the
    /// account, handle, friendships, and everything shared, and signs out.
    /// Returns nil if it was canceled or couldn't delete (with `errorMessage` set).
    func deleteAccount() async -> DeletionResult? {
        guard let account else { return nil }
        var revoked = false
        if let appleRevoker, let appleUserID {
            do {
                try await appleRevoker.revoke(expectedUserID: appleUserID)
                revoked = true
            } catch AppleRevokeError.canceled {
                return nil
            } catch AppleRevokeError.differentAppleAccount {
                errorMessage = AppleRevokeError.differentAppleAccount.errorDescription
                return nil
            } catch {
                // Still delete the data; the person can remove the app from their Apple Account by hand.
                revoked = false
            }
        }
        do {
            try await service.deleteAccount(account)
            signOut()
            return revoked ? .deleted : .deletedButAppleAccessRemains
        } catch {
            errorMessage = "Couldn't delete your friends account: \(error.localizedDescription)"
            return nil
        }
    }

    // MARK: - Refreshing

    func refresh() async {
        guard account != nil else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try await refreshCircleAndFeed()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func refreshCircleAndFeed() async throws {
        guard let accountID else { return }
        async let mine = service.links(from: accountID)
        async let toMe = service.links(to: accountID)
        let (myLinks, linksToMe) = try await (mine, toMe)
        let ids = Set(myLinks.map(\.otherID) + linksToMe.map(\.ownerID))
        let accounts = try await service.accounts(ids: Array(ids))
        circle = FriendCircle.make(myLinks: myLinks, linksToMe: linksToMe, accounts: accounts)
        // iCloud enforces Friends only: exactly the current friends can open
        // the user's shared zone, and the user joins each friend's zone.
        // A failure here shouldn't hide the friends list; it's retried next refresh.
        do {
            try await service.syncShareParticipants(friendIDs: circle.friends.map(\.id))
            try await service.joinShares(of: circle.friends)
        } catch {
            errorMessage = "Couldn't update who can see your shares: \(error.localizedDescription)"
        }
        feed = try await service.feed(friendIDs: circle.friends.map(\.id))
            // A friend who stopped sharing something hides it right away.
            .filter { item in
                guard let owner = person(item.ownerID) else { return false }
                switch item.kind {
                case .review: return owner.sharing.reviews
                case .watch: return owner.sharing.watchActivity
                case .shelf: return owner.sharing.shelf
                }
            }
    }

    // MARK: - Finding people

    enum SearchResult: Equatable {
        case found(SocialAccount)
        case yourself
        case notFound
    }

    /// Looks up an exact @handle. Friends-only accounts are only found
    /// through their invite link, and people who blocked you aren't found.
    func find(handle rawHandle: String, fromInvite: Bool = false) async -> SearchResult {
        let handle = SocialHandle.normalized(rawHandle)
        guard SocialHandle.problem(with: handle) == nil else { return .notFound }
        do {
            guard let found = try await service.account(forHandle: handle) else { return .notFound }
            if found.id == account?.id { return .yourself }
            guard found.isPublic || fromInvite || isFriend(found.id) || hasRequestFrom(found.id) else { return .notFound }
            guard !circle.blockedIDs.contains(found.id) else { return .notFound }
            return .found(found)
        } catch {
            errorMessage = error.localizedDescription
            return .notFound
        }
    }

    // MARK: - Friend requests

    /// Sends a request, or accepts theirs if they already asked.
    func sendRequest(to person: SocialAccount) async {
        await setLink(to: person.id, .friend)
    }

    func accept(_ person: SocialAccount) async {
        await setLink(to: person.id, .friend)
    }

    func decline(_ person: SocialAccount) async {
        await setLink(to: person.id, .declined)
    }

    /// Unfriends, or cancels a request the user sent.
    func remove(_ person: SocialAccount) async {
        await setLink(to: person.id, .removed)
    }

    /// Ends the friendship, hides the person, and stops their requests.
    func block(_ person: SocialAccount) async {
        await setLink(to: person.id, .blocked)
    }

    private func setLink(to otherID: String, _ state: FriendLinkState) async {
        guard let accountID else { return }
        do {
            try await service.saveLink(FriendLink(ownerID: accountID, otherID: otherID, state: state, date: .now))
            try await refreshCircleAndFeed()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Account settings

    func setPublic(_ isPublic: Bool) async {
        guard var updated = account else { return }
        updated.isPublic = isPublic
        await save(updated)
    }

    func setSharing(_ sharing: SocialSharing) async {
        guard var updated = account else { return }
        updated.sharing = sharing
        await save(updated)
    }

    /// Keeps the friends account's name in step with the profile.
    func syncDisplayName(_ name: String) async {
        guard var updated = account, !name.trimmed.isEmpty, updated.displayName != name.trimmed else { return }
        updated.displayName = name.trimmed
        await save(updated)
    }

    private func save(_ updated: SocialAccount) async {
        let previous = account
        account = updated
        do {
            try await service.updateAccount(updated)
        } catch {
            account = previous
            errorMessage = "Couldn't save your friends settings: \(error.localizedDescription)"
        }
    }

    // MARK: - Publishing

    /// Sends what the user shares from their shelf, following their sharing
    /// switches. Only changes are sent. Quietly does nothing when signed out.
    func publish(_ titles: [OwnedTitle]) async {
        guard let account else { return }
        let items = Self.sharedItems(from: titles, ownerID: account.id, sharing: account.sharing)
        guard items != lastPublished else { return }
        do {
            try await service.publish(items, ownerID: account.id)
            lastPublished = items
        } catch {
            // Tried again on the next shelf change; not worth interrupting the user.
            lastPublished = nil
        }
    }

    /// The reviews, recent watches, and shelf titles to share. Who watched
    /// with you and family ratings are never included. A watch with an
    /// unknown date is shared with the moment it was marked watched.
    static func sharedItems(from titles: [OwnedTitle], ownerID: String, sharing: SocialSharing) -> [FeedItem] {
        var items: [FeedItem] = []
        for title in titles {
            let key = itemKey(for: title)
            let poster = title.posterPath.flatMap { $0.isEmpty ? nil : $0 }
            if sharing.reviews, let review = title.review {
                items.append(FeedItem(
                    id: "review-\(key)", ownerID: ownerID, kind: .review, title: title.title, year: title.year,
                    date: review.date, rating: review.rating, text: review.text.trimmed.isEmpty ? nil : review.text.trimmed,
                    posterPath: poster))
            }
            // Titles only in the user's history share their reviews and watches, not a shelf post.
            if sharing.shelf, title.isOnShelf {
                items.append(FeedItem(
                    id: "shelf-\(key)", ownerID: ownerID, kind: .shelf, title: title.title, year: title.year,
                    date: title.dateAdded, format: title.format, posterPath: poster))
            }
            // Another copy (say, the 4K of a movie already on DVD) is its own post.
            if sharing.shelf, title.isOnShelf {
                for copy in title.extraCopies {
                    items.append(FeedItem(
                        id: "copy-\(copy.id.uuidString)", ownerID: ownerID, kind: .shelf, title: title.title, year: title.year,
                        date: copy.dateAdded, format: copy.format, posterPath: poster))
                }
            }
        }
        if sharing.watchActivity {
            let watches = titles.flatMap { title in title.yourWatches.map { (title, $0) } }
                .sorted { $0.1.date > $1.1.date }
                .prefix(sharedWatchLimit)
            for (title, watch) in watches {
                items.append(FeedItem(
                    id: "watch-\(itemKey(for: title))-\(Int(watch.date.timeIntervalSince1970))", ownerID: ownerID, kind: .watch,
                    title: title.title, year: title.year, date: watch.date,
                    text: watch.note.trimmed.isEmpty ? nil : watch.note.trimmed,
                    posterPath: title.posterPath.flatMap { $0.isEmpty ? nil : $0 }))
            }
        }
        return items
    }

    /// Stable across launches: the TMDB ID, or the title and year for hand-entered titles.
    private static func itemKey(for title: OwnedTitle) -> String {
        if let catalogID = title.catalogID { return title.kind == .tvShow ? "tmdbtv\(catalogID)" : "tmdb\(catalogID)" }
        return "\(title.title.lowercased())-\(title.year.map(String.init) ?? "")"
    }

    // MARK: - Reporting

    /// A pre-filled email reporting a person or something they shared, or
    /// nil until `AppInfo.feedbackEmail` is set.
    func reportURL(for person: SocialAccount, item: FeedItem? = nil) -> URL? {
        guard let email = AppInfo.feedbackEmail else { return nil }
        var lines = [
            "Reporting @\(person.handle) (\(person.id))",
        ]
        if let item {
            lines.append("Item: \(item.kind.rawValue), \(item.titleWithYear), \(item.date.displayText)")
            if let text = item.text { lines.append("Text: \(text)") }
        }
        lines.append("Reported by @\(account?.handle ?? "unknown")")
        lines.append("")
        lines.append("What's wrong:")
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = email
        components.queryItems = [
            URLQueryItem(name: "subject", value: "Movie Library report: @\(person.handle)"),
            URLQueryItem(name: "body", value: lines.joined(separator: "\n")),
        ]
        return components.url
    }
}
