//
//  CloudKitSocialService.swift
//  MovieCollection
//
//  Purpose: Social data in CloudKit. Two places:
//  - The public database holds what people need to find and friend each
//    other: Account ("Account_<iCloud user>": handle, name, Public or
//    Friends only, sharing switches, and the link to their shared zone),
//    Handle ("Handle_<handle>", so handles are unique), and FriendLink
//    ("Link_<owner>_<other>", the owner's side of a friendship). Anyone
//    using the app can read these, but only a record's creator can change
//    it, which is why each person writes only their own links.
//  - Shared items (reviews, watches, shelf titles) are Activity records in
//    a "Shared" zone in each person's *private* database. The zone is
//    shared with a CKShare whose only participants are that person's
//    current friends, so iCloud itself keeps everyone else out. Friends
//    accept the share and read it from their shared database.
//  Used in: SocialViewModel (through SocialService).
//

import CloudKit
import CryptoKit
import Foundation

nonisolated struct CloudKitSocialService: SocialService {
    static let containerIdentifier = AppInfo.iCloudContainer ?? "iCloud.brownk1.MovieCollection"
    /// The private zone holding what the user shares with friends.
    static let sharedZoneName = "Shared"

    private enum RecordType {
        static let account = "Account"
        static let handle = "Handle"
        static let link = "FriendLink"
        static let activity = "Activity"
    }

    /// Made the first time Friends needs it, not at launch: creating a
    /// container stops the app if the iCloud capability is missing.
    private static let sharedContainer = CKContainer(identifier: containerIdentifier)

    private let injectedContainer: CKContainer?
    private var container: CKContainer { injectedContainer ?? Self.sharedContainer }
    private var publicDB: CKDatabase { container.publicCloudDatabase }
    private var privateDB: CKDatabase { container.privateCloudDatabase }
    private var sharedDB: CKDatabase { container.sharedCloudDatabase }
    private var myZoneID: CKRecordZone.ID {
        CKRecordZone.ID(zoneName: Self.sharedZoneName, ownerName: CKCurrentUserDefaultName)
    }

    /// - Parameter container: Nil uses the app's iCloud container.
    init(container: CKContainer? = nil) {
        injectedContainer = container
    }

    // MARK: - Accounts

    func currentAccountID() async throws -> String {
        guard try await container.accountStatus() == .available else { throw SocialError.noICloud }
        let userID = try await container.userRecordID()
        return Self.accountID(forUserRecordName: userID.recordName)
    }

    func account(id: String) async throws -> SocialAccount? {
        try await fetch(recordName: id).flatMap(Self.account(from:))
    }

    func accounts(ids: [String]) async throws -> [String: SocialAccount] {
        guard !ids.isEmpty else { return [:] }
        var found: [String: SocialAccount] = [:]
        // Fetch in batches to stay under CloudKit's per-request limit.
        for batch in ids.chunked(into: 200) {
            let results = try await publicDB.records(for: batch.map { CKRecord.ID(recordName: $0) })
            for case .success(let record) in results.values {
                if let account = Self.account(from: record) { found[account.id] = account }
            }
        }
        return found
    }

    func account(forHandle handle: String) async throws -> SocialAccount? {
        guard let handleRecord = try await fetch(recordName: Self.handleRecordName(handle)),
            let accountID = handleRecord["account"] as? String
        else { return nil }
        return try await account(id: accountID)
    }

    func createAccount(_ account: SocialAccount) async throws {
        let handleRecord = CKRecord(recordType: RecordType.handle, recordID: CKRecord.ID(recordName: Self.handleRecordName(account.handle)))
        handleRecord["account"] = account.id
        do {
            // A new record with the "unchanged" policy fails if the name exists.
            _ = try await publicDB.modifyRecords(saving: [handleRecord], deleting: [], savePolicy: .ifServerRecordUnchanged)
                .saveResults[handleRecord.recordID]?.get()
        } catch let error as CKError where error.code == .serverRecordChanged {
            // Fine if it's this user's own handle from an earlier setup.
            let existing = try await fetch(recordName: handleRecord.recordID.recordName)
            guard existing?["account"] as? String == account.id else { throw SocialError.handleTaken }
        }
        try await updateAccount(account)
    }

    func updateAccount(_ account: SocialAccount) async throws {
        try await upsert(recordName: account.id, type: RecordType.account) { record in
            record["handle"] = account.handle
            record["displayName"] = account.displayName
            record["isPublic"] = account.isPublic ? 1 : 0
            record["sharesReviews"] = account.sharing.reviews ? 1 : 0
            record["sharesShelf"] = account.sharing.shelf ? 1 : 0
            record["sharesWatchActivity"] = account.sharing.watchActivity ? 1 : 0
            record["shareURL"] = account.shareURL?.absoluteString
        }
    }

    // MARK: - Links

    func links(from accountID: String) async throws -> [FriendLink] {
        try await allRecords(RecordType.link, NSPredicate(format: "owner == %@", accountID)).compactMap(Self.link(from:))
    }

    func links(to accountID: String) async throws -> [FriendLink] {
        try await allRecords(RecordType.link, NSPredicate(format: "other == %@", accountID)).compactMap(Self.link(from:))
    }

    func saveLink(_ link: FriendLink) async throws {
        try await upsert(recordName: "Link_\(link.ownerID)_\(link.otherID)", type: RecordType.link) { record in
            record["owner"] = link.ownerID
            record["other"] = link.otherID
            record["state"] = link.state.rawValue
            record["date"] = link.date
        }
    }

    // MARK: - Sharing with friends

    func prepareSharing(for account: SocialAccount) async throws -> SocialAccount {
        // Saving a zone that already exists is fine; it's left as it is.
        _ = try await privateDB.modifyRecordZones(saving: [CKRecordZone(zoneID: myZoneID)], deleting: [])
        var share = try await fetchMyShare()
        if share == nil { share = try await newShare() }
        var updated = account
        updated.shareURL = share?.url
        if updated.shareURL != account.shareURL {
            try await updateAccount(updated)
        }
        return updated
    }

    func syncShareParticipants(friendIDs: [String]) async throws {
        guard let share = try await fetchMyShare() else { return }
        let wanted = Set(friendIDs.compactMap(Self.userRecordName(forAccountID:)))
        var changed = false

        // Everyone who isn't a friend anymore loses access.
        for participant in share.participants where participant.role != .owner {
            let name = participant.userIdentity.userRecordID?.recordName
            if name.map({ !wanted.contains($0) }) ?? true {
                share.removeParticipant(participant)
                changed = true
            }
        }
        // New friends get read-only access.
        let current = Set(share.participants.compactMap { $0.userIdentity.userRecordID?.recordName })
        for name in wanted.subtracting(current) {
            let participant = try await container.shareParticipant(forUserRecordID: CKRecord.ID(recordName: name))
            participant.permission = .readOnly
            share.addParticipant(participant)
            changed = true
        }
        if changed {
            try await modify(privateDB, saving: [share], deleting: [])
        }
    }

    func joinShares(of friends: [SocialAccount]) async throws {
        for friend in friends {
            guard let url = friend.shareURL else { continue }
            do {
                let metadata = try await container.shareMetadata(for: url)
                if metadata.participantStatus == .pending {
                    _ = try await container.accept(metadata)
                }
            } catch {
                // Usually the friend's phone hasn't added this user to their
                // share yet. It works on a later refresh.
                continue
            }
        }
    }

    // MARK: - Feed

    /// The most items the feed shows.
    static let feedLimit = 200

    func feed(friendIDs: [String]) async throws -> [FeedItem] {
        let wantedOwners = Set(friendIDs.compactMap(Self.userRecordName(forAccountID:)))
        guard !wantedOwners.isEmpty else { return [] }
        // Only zones a friend shared with this user show up here at all.
        let zones = try await sharedDB.allRecordZones().filter { wantedOwners.contains($0.zoneID.ownerName) }
        var items: [FeedItem] = []
        for zone in zones {
            items += try await zoneRecords(sharedDB, zone.zoneID)
                .filter { $0.recordType == RecordType.activity }
                .compactMap(Self.item(from:))
        }
        return Array(items.sorted { $0.date > $1.date }.prefix(Self.feedLimit))
    }

    func publish(_ items: [FeedItem], ownerID: String) async throws {
        let existing = try await zoneRecords(privateDB, myZoneID).filter { $0.recordType == RecordType.activity }
        let existingByName = Dictionary(existing.map { ($0.recordID.recordName, $0) }, uniquingKeysWith: { first, _ in first })

        var toSave: [CKRecord] = []
        var wanted: Set<String> = []
        for item in items {
            let name = Self.activityRecordName(ownerID: ownerID, itemID: item.id)
            wanted.insert(name)
            let record =
                existingByName[name]
                ?? CKRecord(recordType: RecordType.activity, recordID: CKRecord.ID(recordName: name, zoneID: myZoneID))
            // Only send what changed, so republishing an unchanged shelf costs nothing.
            if Self.item(from: record) != item {
                Self.fill(record, with: item)
                toSave.append(record)
            }
        }
        let toDelete = existingByName.filter { !wanted.contains($0.key) }.map(\.value.recordID)
        try await modify(privateDB, saving: toSave, deleting: toDelete)
    }

    // MARK: - Deleting

    func deleteAccount(_ account: SocialAccount) async throws {
        // Deleting the zone removes the share and everything shared with it.
        do {
            _ = try await privateDB.modifyRecordZones(saving: [], deleting: [myZoneID])
        } catch let error as CKError where error.code == .zoneNotFound {
            // Nothing was shared yet.
        }
        let links = try await allRecords(RecordType.link, NSPredicate(format: "owner == %@", account.id))
        let ids = links.map(\.recordID) + [
            CKRecord.ID(recordName: Self.handleRecordName(account.handle)),
            CKRecord.ID(recordName: account.id),
        ]
        try await modify(publicDB, saving: [], deleting: ids)
    }

    // MARK: - Record helpers

    private func fetch(recordName: String) async throws -> CKRecord? {
        do {
            return try await publicDB.record(for: CKRecord.ID(recordName: recordName))
        } catch let error as CKError where error.code == .unknownItem {
            return nil
        }
    }

    /// The share for the user's Shared zone, or nil if it hasn't been made yet.
    private func fetchMyShare() async throws -> CKShare? {
        do {
            return try await privateDB.record(for: CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: myZoneID)) as? CKShare
        } catch let error as CKError where error.code == .unknownItem || error.code == .zoneNotFound {
            return nil
        }
    }

    /// Shares the whole zone with no one yet. `publicPermission` stays `.none`,
    /// so only people added as participants can ever open it.
    private func newShare() async throws -> CKShare {
        let share = CKShare(recordZoneID: myZoneID)
        share[CKShare.SystemFieldKey.title] = "Movie Library friends"
        share.publicPermission = .none
        let result = try await privateDB.modifyRecords(saving: [share], deleting: [])
        guard let saved = try result.saveResults[share.recordID]?.get() as? CKShare else { return share }
        return saved
    }

    /// Fetches the record (or starts a new one) in the public database, applies the changes, and saves it.
    private func upsert(recordName: String, type: String, change: (CKRecord) -> Void) async throws {
        let record = try await fetch(recordName: recordName) ?? CKRecord(recordType: type, recordID: CKRecord.ID(recordName: recordName))
        change(record)
        try await modify(publicDB, saving: [record], deleting: [])
    }

    /// Saves and deletes in batches, throwing the first failure.
    private func modify(_ database: CKDatabase, saving: [CKRecord], deleting: [CKRecord.ID]) async throws {
        let batchSize = 200
        for batch in saving.chunked(into: batchSize) {
            let result = try await database.modifyRecords(saving: batch, deleting: [], savePolicy: .changedKeys)
            for case .failure(let error) in result.saveResults.values { throw error }
        }
        for batch in deleting.chunked(into: batchSize) {
            let result = try await database.modifyRecords(saving: [], deleting: batch)
            for case .failure(let error) in result.deleteResults.values {
                // Already gone is fine.
                if (error as? CKError)?.code != .unknownItem { throw error }
            }
        }
    }

    /// Every public record matching the predicate, following CloudKit's page cursors.
    private func allRecords(_ type: String, _ predicate: NSPredicate) async throws -> [CKRecord] {
        var (results, cursor) = try await publicDB.records(matching: CKQuery(recordType: type, predicate: predicate))
        var records = results.compactMap { try? $0.1.get() }
        while let next = cursor {
            (results, cursor) = try await publicDB.records(continuingMatchFrom: next)
            records += results.compactMap { try? $0.1.get() }
        }
        return records
    }

    /// Every record in a zone. Returns nothing if the zone doesn't exist yet.
    private func zoneRecords(_ database: CKDatabase, _ zoneID: CKRecordZone.ID) async throws -> [CKRecord] {
        var records: [CKRecord] = []
        var token: CKServerChangeToken?
        var moreComing = true
        do {
            while moreComing {
                let changes = try await database.recordZoneChanges(inZoneWith: zoneID, since: token)
                records += changes.modificationResultsByID.values.compactMap { try? $0.get().record }
                token = changes.changeToken
                moreComing = changes.moreComing
            }
        } catch let error as CKError where error.code == .zoneNotFound {
            return []
        }
        return records
    }

    // MARK: - Converting records

    private static func accountID(forUserRecordName name: String) -> String { "Account_\(name)" }

    /// The iCloud user record name inside an account ID, e.g. "_ab12…".
    private static func userRecordName(forAccountID id: String) -> String? {
        let prefix = "Account_"
        guard id.hasPrefix(prefix) else { return nil }
        return String(id.dropFirst(prefix.count))
    }

    private static func handleRecordName(_ handle: String) -> String { "Handle_\(handle)" }

    /// A short, record-name-safe name for one shared item.
    private static func activityRecordName(ownerID: String, itemID: String) -> String {
        let digest = SHA256.hash(data: Data("\(ownerID)|\(itemID)".utf8))
        return "Act_" + digest.prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    private static func account(from record: CKRecord) -> SocialAccount? {
        guard let handle = record["handle"] as? String, let name = record["displayName"] as? String else { return nil }
        return SocialAccount(
            id: record.recordID.recordName,
            handle: handle,
            displayName: name,
            isPublic: (record["isPublic"] as? Int64 ?? 0) == 1,
            sharing: SocialSharing(
                reviews: (record["sharesReviews"] as? Int64 ?? 1) == 1,
                shelf: (record["sharesShelf"] as? Int64 ?? 1) == 1,
                watchActivity: (record["sharesWatchActivity"] as? Int64 ?? 1) == 1
            ),
            shareURL: (record["shareURL"] as? String).flatMap(URL.init(string:))
        )
    }

    private static func link(from record: CKRecord) -> FriendLink? {
        guard let owner = record["owner"] as? String,
            let other = record["other"] as? String,
            let state = (record["state"] as? String).flatMap(FriendLinkState.init(rawValue:))
        else { return nil }
        return FriendLink(ownerID: owner, otherID: other, state: state, date: record["date"] as? Date ?? .distantPast)
    }

    private static func item(from record: CKRecord) -> FeedItem? {
        guard let itemID = record["itemID"] as? String,
            let owner = record["owner"] as? String,
            let kind = (record["kind"] as? String).flatMap(FeedItem.Kind.init(rawValue:)),
            let title = record["title"] as? String,
            let date = record["date"] as? Date
        else { return nil }
        return FeedItem(
            id: itemID,
            ownerID: owner,
            kind: kind,
            title: title,
            year: (record["year"] as? Int64).map(Int.init),
            date: date,
            rating: record["rating"] as? Double,
            text: record["text"] as? String,
            format: (record["format"] as? String).flatMap(MediaFormat.init(rawValue:)),
            posterPath: record["posterPath"] as? String
        )
    }

    private static func fill(_ record: CKRecord, with item: FeedItem) {
        record["itemID"] = item.id
        record["owner"] = item.ownerID
        record["kind"] = item.kind.rawValue
        record["title"] = item.title
        record["year"] = item.year.map(Int64.init)
        record["date"] = item.date
        record["rating"] = item.rating
        record["text"] = item.text
        record["format"] = item.format?.rawValue
        record["posterPath"] = item.posterPath
    }
}

nonisolated extension Array {
    /// Splits the array into pieces of at most `size` elements.
    func chunked(into size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map { Array(self[$0..<Swift.min($0 + size, count)]) }
    }
}
