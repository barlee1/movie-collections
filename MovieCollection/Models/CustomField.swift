//
//  CustomField.swift
//  MovieCollection
//
//  Purpose: Custom fields: things the user tracks across every title, like
//  "Region", "Steelbook", or "Bought from". Each field has a type, and each
//  title can have one value for it. Stays on the phone and isn't shared.
//  Used in: Settings › Organizing › Custom fields, the detail screen, the
//  Edit form, the Shelf filter, and spreadsheet import and export.
//  Part of SchemaV9 (see SchemaVersions.swift); the app uses the typealiases.
//

import Foundation
import SwiftData

/// The kinds of value a custom field holds.
nonisolated enum CustomFieldKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case text = "Text"
    case number = "Number"
    case yesNo = "Yes/No"
    case date = "Date"
    case choice = "Choice"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .text: "textformat"
        case .number: "number"
        case .yesNo: "checkmark.circle"
        case .date: "calendar"
        case .choice: "list.bullet"
        }
    }

    /// e.g. "Like \"Bought from\""
    var example: String {
        switch self {
        case .text: "Like \"Bought from\""
        case .number: "Like \"Price paid\""
        case .yesNo: "Like \"Steelbook\""
        case .date: "Like \"Watched in theaters\""
        case .choice: "Like \"Region\": A, B, or Free"
        }
    }
}

extension SchemaV9 {
    @Model
    final class CustomField {
        var id: UUID = UUID()
        var name: String = ""
        var kind: CustomFieldKind = CustomFieldKind.text
        /// The options for a Choice field, in the user's order.
        var options: [String] = []
        /// Position in Settings, the detail screen, and the Edit form.
        var sortOrder: Int = 0

        @Relationship(deleteRule: .cascade, inverse: \CustomFieldValue.field)
        var storedValues: [CustomFieldValue]? = []
        /// `storedValues`, never nil. (iCloud sync needs the stored relationship to be optional.)
        var values: [CustomFieldValue] {
            get { storedValues ?? [] }
            set { storedValues = newValue }
        }

        init(name: String, kind: CustomFieldKind, options: [String] = [], sortOrder: Int) {
            self.id = UUID()
            self.name = name
            self.kind = kind
            self.options = options
            self.sortOrder = sortOrder
        }
    }

    /// One title's value for one field. Only the property for the field's kind is used.
    @Model
    final class CustomFieldValue {
        var field: CustomField?
        var ownedTitle: OwnedTitle?
        /// Set instead of `ownedTitle` for a value on one of a title's extra copies.
        var copy: TitleCopy?
        /// Text and Choice fields.
        var text: String?
        var number: Double?
        var flag: Bool?
        var date: Date?

        init() {}
    }
}

extension SchemaV9.CustomFieldValue {
    /// The value as shown on the detail screen, e.g. "Yes", "$19.99" style numbers, or "Nov 9, 2026".
    /// Nil when there's nothing to show.
    var displayText: String? {
        guard let kind = field?.kind else { return nil }
        switch kind {
        case .text, .choice:
            guard let text = text?.trimmed, !text.isEmpty else { return nil }
            return text
        case .number:
            return number.map { $0.formatted(.number.precision(.fractionLength(0...2))) }
        case .yesNo:
            return flag.map { $0 ? "Yes" : "No" }
        case .date:
            return date?.displayText
        }
    }

    /// The value as one CSV cell: dates as YYYY-MM-DD, yes/no as "Yes"/"No".
    var csvText: String {
        guard let kind = field?.kind else { return "" }
        switch kind {
        case .text, .choice: return text ?? ""
        case .number: return number.map { $0.formatted(.number.precision(.fractionLength(0...2)).grouping(.never)) } ?? ""
        case .yesNo: return flag.map { $0 ? "Yes" : "No" } ?? ""
        case .date: return date.map { $0.formatted(.iso8601.year().month().day()) } ?? ""
        }
    }
}

extension SchemaV9.OwnedTitle {
    /// This title's value for a field, if it has one.
    func customValue(for field: CustomField) -> CustomFieldValue? {
        customValues.first { $0.field?.id == field.id }
    }
}
