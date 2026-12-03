//
//  EditTitleView.swift
//  MovieCollection
//
//  Purpose: The full-screen Edit form for a title: film rating, how the user
//  has it (format and service), where a disc is (and who borrowed it), tags,
//  their custom fields, and their half-star review. Also removes the title from the shelf. Watch
//  history is edited on the detail screen. Leaving with unsaved changes asks first.
//  Used in: RootTabView (Route.editTitle), opened from the detail screen's Edit.
//

import SwiftUI

struct EditTitleView: View {
    @State private var viewModel: EditTitleViewModel
    @State private var isConfirmingRemove = false
    @State private var isConfirmingDiscard = false
    @Environment(\.dismiss) private var dismiss
    /// Called after the title is removed, so its detail screen can close too.
    private let onRemoved: () -> Void

    init(title: OwnedTitle, appModel: AppViewModel, startWithReview: Bool = false, onRemoved: @escaping () -> Void) {
        _viewModel = State(initialValue: EditTitleViewModel(title: title, appModel: appModel, startWithReview: startWithReview))
        self.onRemoved = onRemoved
    }

    var body: some View {
        Form {
            Section {
                Text(viewModel.title.title)
                    .font(Theme.Fonts.heading(26, relativeTo: .title))
                    .accessibilityAddTraits(.isHeader)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
            }

            Section("Film rating") {
                FlowLayout {
                    ForEach(viewModel.title.kind.ratingOptions) { rating in
                        ChipButton(label: rating.label, isOn: viewModel.filmRating == rating, size: .small) {
                            viewModel.filmRating = viewModel.filmRating == rating ? nil : rating
                        }
                    }
                }
                .padding(.vertical, 6)
            }

            Section("How you have it") {
                formatPicker
            }

            if viewModel.format.isPhysical {
                Section {
                    DiscLocationPicker(
                        locations: viewModel.locationOptions,
                        selection: $viewModel.location,
                        loanedTo: $viewModel.loanedTo,
                        loanedOn: $viewModel.loanedOn,
                        dueBack: $viewModel.dueBack
                    )
                    .padding(.vertical, 6)
                }
            }

            Section {
                TagsField(tags: $viewModel.tags)
                    .padding(.vertical, 6)
            }

            if !viewModel.customFields.isEmpty {
                Section("Your fields") {
                    ForEach(viewModel.customFields) { field in
                        CustomFieldInput(
                            field: field,
                            draft: Binding(
                                get: { viewModel.customDraft(for: field) },
                                set: { viewModel.customDrafts[field.id] = $0 }
                            ))
                    }
                }
            }

            Section("Your review") {
                reviewFields
            }

            Section {
                Button("Remove from shelf", role: .destructive) {
                    isConfirmingRemove = true
                }
                .font(Theme.Fonts.body(16, weight: .semibold))
                .foregroundStyle(Theme.Colors.error)
            }
        }
        .font(Theme.Fonts.body(16))
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .tint(Theme.Colors.action)
        .themedScreen(showsNavigationBar: true)
        .navigationTitle("Edit")
        .navigationBarTitleDisplayMode(.inline)
        // Cancel and Save replace the back button, so changes are never lost by accident.
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    if viewModel.hasChanges {
                        isConfirmingDiscard = true
                    } else {
                        dismiss()
                    }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    if viewModel.save() { dismiss() }
                }
                .disabled(!viewModel.canSave)
            }
        }
        .confirmationDialog("Discard your changes?", isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
            Button("Discard Changes", role: .destructive) { dismiss() }
            Button("Keep Editing", role: .cancel) {}
        }
        .confirmationDialog(
            "Remove \(viewModel.title.title) from your shelf?",
            isPresented: $isConfirmingRemove,
            titleVisibility: .visible
        ) {
            Button("Remove", role: .destructive) {
                if viewModel.removeFromShelf() { onRemoved() }
            }
        } message: {
            Text("Your review of it will be deleted too.")
        }
    }

    // MARK: - Sections

    @ViewBuilder
    private var formatPicker: some View {
        FlowLayout {
            ForEach(MediaFormat.allCases) { format in
                ChipButton(label: format.rawValue, isOn: viewModel.format == format, size: .small) {
                    viewModel.format = format
                }
            }
        }
        .padding(.vertical, 6)
        if viewModel.format.needsService {
            VStack(alignment: .leading, spacing: 10) {
                SectionLabel(text: viewModel.format == .streaming ? "Streaming on" : "Digital copy on", size: 12)
                FlowLayout {
                    ForEach(viewModel.format.allowedServices) { service in
                        ChipButton(label: service.rawValue, isOn: viewModel.service == service, size: .small) {
                            viewModel.service = service
                        }
                    }
                }
                if viewModel.needsService {
                    Text("Pick a service to save.")
                        .font(Theme.Fonts.body(13, relativeTo: .footnote))
                        .foregroundStyle(Theme.Colors.error)
                }
            }
            .padding(.vertical, 6)
        }
    }

    @ViewBuilder
    private var reviewFields: some View {
        Toggle("I've reviewed it", isOn: $viewModel.hasReview.animation())
        if viewModel.hasReview {
            HalfStarPicker(rating: $viewModel.rating)
                .accessibilityIdentifier("edit.rating")
                .padding(.vertical, 4)
            TextField("What did you think?", text: $viewModel.reviewText, axis: .vertical)
                .accessibilityIdentifier("edit.reviewText")
                .lineLimit(4...10)
                .font(Theme.Fonts.body(15))
        }
    }
}

// MARK: - Custom field input

/// The right control for one custom field: a text field, number field,
/// Yes/No choice, date, or menu of choices.
private struct CustomFieldInput: View {
    let field: CustomField
    @Binding var draft: CustomValueDraft

    var body: some View {
        switch field.kind {
        case .text:
            TextField(field.name, text: Binding(get: { draft.text ?? "" }, set: { draft.text = $0 }))
                .accessibilityLabel(field.name)
        case .number:
            HStack {
                Text(field.name)
                Spacer()
                TextField(
                    "Number",
                    value: Binding(get: { draft.number }, set: { draft.number = $0 }),
                    format: .number
                )
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 140)
                .accessibilityLabel(field.name)
            }
        case .yesNo:
            Picker(field.name, selection: Binding(get: { draft.flag }, set: { draft.flag = $0 })) {
                Text("Not set").tag(Bool?.none)
                Text("Yes").tag(Bool?.some(true))
                Text("No").tag(Bool?.some(false))
            }
        case .date:
            Toggle(field.name, isOn: Binding(
                get: { draft.date != nil },
                set: { draft.date = $0 ? (draft.date ?? .now) : nil }
            ))
            if let date = draft.date {
                DateRow(label: "Date", selection: Binding(get: { date }, set: { draft.date = $0 }))
            }
        case .choice:
            Picker(field.name, selection: Binding(get: { draft.text }, set: { draft.text = $0 })) {
                Text("Not set").tag(String?.none)
                ForEach(field.options, id: \.self) { option in
                    Text(option).tag(String?.some(option))
                }
            }
        }
    }
}
