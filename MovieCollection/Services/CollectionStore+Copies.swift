//
//  CollectionStore+Copies.swift
//  MovieCollection
//
//  Purpose: A title's second and later copies (see TitleCopy): adding,
//  changing, and removing them. A title's first copy is the title's own
//  fields, so removing it moves the best extra copy into those fields.
//  Used in: AppViewModel+Copies.
//

import Foundation
import SwiftData

/// What the user picked for a copy in the add form, the scanner, or the copy editor.
struct CopyDraft: Equatable {
    var format: MediaFormat = .dvd
    var physicalMedia: PhysicalMedia = .dvd
    var service: StreamingService?
    var edition: String = ""
    var ownedSeasons: [Int] = []
    /// Where a physical copy goes. Nil puts it on the Shelf.
    var location: StorageLocation?

    init(
        format: MediaFormat = .dvd, physicalMedia: PhysicalMedia = .dvd, service: StreamingService? = nil,
        edition: String = "", ownedSeasons: [Int] = [], location: StorageLocation? = nil
    ) {
        self.format = format
        self.physicalMedia = physicalMedia
        self.service = service
        self.edition = edition
        self.ownedSeasons = ownedSeasons
        self.location = location
    }

    /// A copy's current values, for editing it.
    init(_ copy: any CopyDetails) {
        self.init(
            format: copy.format, physicalMedia: copy.physicalMedia, service: copy.service, edition: copy.edition,
            ownedSeasons: copy.ownedSeasons, location: copy.isLoanedOut ? nil : copy.storageLocation)
    }

    /// "Blu-ray · Director's Cut" for the prompt and lists.
    var name: String {
        let format = self.format.isPhysical ? physicalMedia.rawValue : self.format.rawValue
        let edition = edition.trimmed
        return edition.isEmpty ? format : "\(format) · \(edition)"
    }
}

extension CollectionStore {
    /// Adds another copy of a title the user already has, and saves.
    @discardableResult
    func addCopy(_ draft: CopyDraft, to title: OwnedTitle) throws -> TitleCopy {
        let copy = TitleCopy(
            format: draft.format, physicalMedia: draft.physicalMedia, service: draft.service,
            edition: draft.edition.trimmed, ownedSeasons: draft.ownedSeasons.sorted())
        context.insert(copy)
        title.extraCopies.append(copy)
        if draft.format.isPhysical {
            copy.storageLocation = try draft.location ?? builtInLocation(.shelf)
        }
        try context.save()
        return copy
    }

    /// Changes how and where a copy (the title's first, or an extra one) is
    /// kept, and saves. A loaned copy stays loaned unless its format stops
    /// being physical.
    func updateCopy(_ copy: any CopyDetails, with draft: CopyDraft) throws {
        copy.format = draft.format
        copy.physicalMedia = draft.physicalMedia
        copy.service = draft.format.needsService ? draft.service : nil
        copy.edition = draft.edition.trimmed
        copy.ownedSeasons = draft.ownedSeasons.sorted()
        if draft.format.isPhysical, !copy.isLoanedOut, let location = draft.location {
            copy.storageLocation = location
        }
        try settleLocation(of: copy)
        try context.save()
    }

    /// Removes one copy and saves. Removing the title's own first copy moves
    /// the best extra copy into the title's fields. Returns false when it's
    /// the only copy: the caller decides whether the title stays in history.
    @discardableResult
    func deleteCopy(_ copy: any CopyDetails, of title: OwnedTitle) throws -> Bool {
        if let extra = copy as? TitleCopy {
            title.extraCopies.removeAll { $0 === extra }
            context.delete(extra)
            try context.save()
            return true
        }
        guard let promoted = title.extraCopies.min(by: { $0.qualityRank < $1.qualityRank }) else { return false }
        title.format = promoted.format
        title.physicalMediaName = promoted.physicalMediaName
        title.service = promoted.service
        title.edition = promoted.edition
        title.ownedSeasons = promoted.ownedSeasons
        title.storageLocation = promoted.storageLocation
        title.loanedTo = promoted.loanedTo
        title.loanedOn = promoted.loanedOn
        title.loanDueOn = promoted.loanDueOn
        title.locationBeforeLoanID = promoted.locationBeforeLoanID
        // The removed copy's custom values go; the promoted copy's come over.
        for value in title.customValues { context.delete(value) }
        let values = promoted.customValues
        promoted.customValues = []
        for value in values {
            value.copy = nil
            value.ownedTitle = title
        }
        title.customValues = values
        title.extraCopies.removeAll { $0 === promoted }
        context.delete(promoted)
        try context.save()
        return true
    }
}
