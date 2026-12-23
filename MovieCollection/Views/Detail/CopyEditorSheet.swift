//
//  CopyEditorSheet.swift
//  MovieCollection
//
//  Purpose: Adding another copy of a title, or changing one: its format
//  (and disc type or service), an optional edition name, the seasons it
//  holds for a show, and where a disc is kept. Loans are handled with Loan
//  out on the copy's row, not here.
//  Used in: TitleDetailView (the Copies box).
//

import SwiftUI

struct CopyEditorSheet: View {
    let titleName: String
    /// The copy being changed, or nil to add a new one.
    let copy: (any CopyDetails)?
    /// The show's seasons, or nil for a movie.
    let allSeasons: [Int]?
    let locations: [StorageLocation]
    /// The sheet's title and button, when it isn't adding or editing a copy
    /// (Discover's "Add to shelf").
    var heading: String?
    var saveLabel: String?
    let onSave: (CopyDraft) -> Void

    @State private var draft: CopyDraft
    @Environment(\.dismiss) private var dismiss

    init(
        titleName: String, copy: (any CopyDetails)?, allSeasons: [Int]?, locations: [StorageLocation],
        heading: String? = nil, saveLabel: String? = nil, onSave: @escaping (CopyDraft) -> Void
    ) {
        self.heading = heading
        self.saveLabel = saveLabel
        self.titleName = titleName
        self.copy = copy
        self.allSeasons = allSeasons
        self.locations = locations
        self.onSave = onSave
        _draft = State(initialValue: copy.map(CopyDraft.init) ?? CopyDraft())
    }

    /// Places a disc can be put; loans go through Loan out.
    private var places: [StorageLocation] { locations.filter { $0.role != .loanedOut } }
    private var isLoaned: Bool { copy?.isLoanedOut == true }
    private var canSave: Bool { !(draft.format.needsService && draft.service == nil) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    section("Format") {
                        FlowLayout {
                            ForEach(MediaFormat.allCases) { format in
                                ChipButton(label: format.label, isOn: draft.format == format, size: .small) {
                                    draft.format = format
                                    if let service = draft.service, !format.allowedServices.contains(service) {
                                        draft.service = nil
                                    }
                                }
                            }
                        }
                    }
                    if draft.format.isPhysical {
                        section("Physical format") {
                            PhysicalMediaPicker(selection: $draft.physicalMedia)
                        }
                    }
                    if draft.format.needsService {
                        section(draft.format == .streaming ? "Streaming on" : "Digital copy on") {
                            FlowLayout {
                                ForEach(draft.format.allowedServices) { service in
                                    ChipButton(label: service.rawValue, isOn: draft.service == service, size: .small) {
                                        draft.service = service
                                    }
                                }
                            }
                        }
                    }
                    section("Edition (optional)") {
                        TextField("Like Director's Cut or Steelbook", text: $draft.edition)
                            .textInputAutocapitalization(.words)
                            .padding(12)
                            .background(Theme.Colors.surface, in: .rect(cornerRadius: Theme.Radius.md))
                            .accessibilityIdentifier("copy.edition")
                    }
                    if let allSeasons, draft.format != .streaming {
                        section("Seasons in this copy") {
                            OwnedSeasonsPicker(selection: $draft.ownedSeasons, allSeasons: allSeasons)
                        }
                    }
                    if draft.format.isPhysical {
                        section("Where it's kept") {
                            if isLoaned {
                                Text("It's loaned out. Mark it returned to choose where it goes.")
                                    .font(Theme.Fonts.body(14, relativeTo: .subheadline))
                                    .foregroundStyle(Theme.Colors.textMuted)
                            } else {
                                FlowLayout {
                                    ForEach(places) { place in
                                        ChipButton(
                                            label: place.name,
                                            isOn: (draft.location ?? places.first { $0.role == .shelf })?.id == place.id,
                                            size: .small
                                        ) { draft.location = place }
                                    }
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Theme.Spacing.page)
                .padding(.vertical, 16)
            }
            .foregroundStyle(Theme.Colors.text)
            .background(Theme.Colors.background.ignoresSafeArea())
            .navigationTitle(heading ?? (copy == nil ? "Add a copy" : "Edit copy"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saveLabel ?? (copy == nil ? "Add" : "Save")) {
                        if !draft.format.isPhysical { draft.location = nil }
                        if draft.format == .streaming || allSeasons == nil { draft.ownedSeasons = [] }
                        onSave(draft)
                        dismiss()
                    }
                    .disabled(!canSave)
                    .accessibilityIdentifier("copy.save")
                }
            }
        }
        .tint(Theme.Colors.action)
        .presentationDetents([.large])
    }

    private func section<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: label, size: 12)
            content()
        }
    }
}

#Preview {
    CopyEditorSheet(titleName: "Inception", copy: nil, allSeasons: nil, locations: []) { _ in }
}
