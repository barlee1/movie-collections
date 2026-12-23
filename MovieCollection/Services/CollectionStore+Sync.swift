//
//  CollectionStore+Sync.swift
//  MovieCollection
//
//  Purpose: Tidies up after iCloud sync. Each device makes its own starter
//  lists and built-in locations (Shelf, Loaned out), and a person may add the
//  same tag on two devices, so after syncing there can be two of each. This
//  merges them into one, moving everything onto the copy with the lowest ID,
//  so every device picks the same survivor and they agree.
//  Used in: AppViewModel (at launch and when iCloud changes arrive).
//

import Foundation
import SwiftData

extension CollectionStore {

    /// Merges duplicate tags, locations, lists, custom fields, and family
    /// members. Returns true if anything changed. Saves.
    @discardableResult
    func mergeDuplicates() throws -> Bool {
        var changed = false
        changed = try mergeTags() || changed
        changed = try mergeLocations() || changed
        changed = try mergeLists() || changed
        changed = try mergeCustomFields() || changed
        changed = try mergeFamilyMembers() || changed
        if context.hasChanges { try context.save() }
        return changed
    }

    // MARK: - Each kind

    private func mergeTags() throws -> Bool {
        let groups = Self.duplicateGroups(try context.fetch(FetchDescriptor<Tag>()), id: \.id) { $0.name.lowercased() }
        for (keeper, extras) in groups {
            for extra in extras {
                for title in extra.titles where !title.tags.contains(where: { $0 === keeper }) {
                    title.tags.append(keeper)
                }
                context.delete(extra)
            }
        }
        return !groups.isEmpty
    }

    private func mergeLocations() throws -> Bool {
        let groups = Self.duplicateGroups(try context.fetch(FetchDescriptor<StorageLocation>()), id: \.id) {
            $0.role.map { "role:\($0.rawValue)" } ?? "name:\($0.name.lowercased())"
        }
        guard !groups.isEmpty else { return false }
        let titles = try allTitles()
        for (keeper, extras) in groups {
            for extra in extras {
                for title in extra.titles { title.storageLocation = keeper }
                // A loaned disc remembers where it goes back to by ID.
                for title in titles where title.locationBeforeLoanID == extra.id {
                    title.locationBeforeLoanID = keeper.id
                }
                context.delete(extra)
            }
        }
        return true
    }

    private func mergeLists() throws -> Bool {
        let groups = Self.duplicateGroups(try context.fetch(FetchDescriptor<MovieList>()), id: \.id) { $0.name.lowercased() }
        for (keeper, extras) in groups {
            for extra in extras {
                var order = (keeper.entries.map(\.sortOrder).max() ?? -1) + 1
                for entry in extra.entries {
                    let isAlreadyThere = keeper.entries.contains {
                        ($0.ownedTitle != nil && $0.ownedTitle === entry.ownedTitle)
                            || ($0.catalogKey != nil && $0.catalogKey == entry.catalogKey)
                    }
                    if isAlreadyThere {
                        context.delete(entry)
                    } else {
                        entry.list = keeper
                        entry.sortOrder = order
                        order += 1
                    }
                }
                context.delete(extra)
            }
        }
        return !groups.isEmpty
    }

    private func mergeCustomFields() throws -> Bool {
        let groups = Self.duplicateGroups(try context.fetch(FetchDescriptor<CustomField>()), id: \.id) {
            "\($0.kind.rawValue):\($0.name.lowercased())"
        }
        for (keeper, extras) in groups {
            for extra in extras {
                for option in extra.options where !keeper.options.contains(option) {
                    keeper.options.append(option)
                }
                for value in extra.values {
                    if let title = value.ownedTitle, title.customValue(for: keeper) == nil {
                        value.field = keeper
                    } else {
                        context.delete(value)
                    }
                }
                context.delete(extra)
            }
        }
        return !groups.isEmpty
    }

    private func mergeFamilyMembers() throws -> Bool {
        let groups = Self.duplicateGroups(try context.fetch(FetchDescriptor<FamilyMember>()), id: \.id) {
            $0.name.lowercased()
        }
        for (keeper, extras) in groups {
            for extra in extras {
                for rating in extra.ratings {
                    let keeperHasOne = keeper.ratings.contains { $0.ownedTitle === rating.ownedTitle }
                    if keeperHasOne {
                        context.delete(rating)
                    } else {
                        rating.member = keeper
                    }
                }
                for watch in extra.watches where !watch.viewers.contains(where: { $0 === keeper }) {
                    watch.viewers.append(keeper)
                }
                context.delete(extra)
            }
        }
        return !groups.isEmpty
    }

    // MARK: - Grouping

    /// Groups items that share a key, keeping the one with the lowest ID.
    /// Only groups with more than one item are returned.
    nonisolated static func duplicateGroups<Item>(
        _ items: [Item], id: (Item) -> UUID, key: (Item) -> String
    ) -> [(keeper: Item, extras: [Item])] {
        Dictionary(grouping: items, by: key).values.compactMap { group in
            guard group.count > 1 else { return nil }
            let sorted = group.sorted { id($0).uuidString < id($1).uuidString }
            return (sorted[0], Array(sorted.dropFirst()))
        }
    }
}
