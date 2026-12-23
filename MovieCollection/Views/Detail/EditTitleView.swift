//
//  EditTitleView.swift
//  MovieCollection
//
//  Purpose: The full-screen Edit form for everything about a title: its name,
//  type, year, runtime, director, cast, genres, overview, and notes; film
//  rating, how the user has it (format and service), where a disc is (and who
//  borrowed it), tags, their custom fields, and their half-star review. Also
//  removes the title from the shelf. Watch history and the poster are changed
//  on the detail screen. Leaving with unsaved changes asks first.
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
                Text(viewModel.name.trimmed.isEmpty ? viewModel.title.title : viewModel.name)
                    .font(Theme.Fonts.heading(26, relativeTo: .title))
                    .accessibilityAddTraits(.isHeader)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
            }

            Section("Movie info") {
                infoFields
            }

            Section {
                TextField("Cast, one name per line", text: $viewModel.castText, axis: .vertical)
                    .lineLimit(3...12)
                    .accessibilityIdentifier("edit.cast")
            } header: {
                Text("Cast")
            } footer: {
                Text("One name per line, in billing order.")
            }

            Section("Overview") {
                TextField("What it's about", text: $viewModel.overview, axis: .vertical)
                    .lineLimit(3...12)
                    .accessibilityIdentifier("edit.overview")
            }

            Section("Your notes") {
                TextField("Like \"Signed copy\" or \"Watch with Dad\"", text: $viewModel.notes, axis: .vertical)
                    .lineLimit(2...8)
                    .accessibilityIdentifier("edit.notes")
            }

            Section("Film rating") {
                FlowLayout {
                    ForEach(viewModel.kind.ratingOptions) { rating in
                        ChipButton(label: rating.label, isOn: viewModel.filmRating == rating, size: .small) {
                            viewModel.filmRating = viewModel.filmRating == rating ? nil : rating
                        }
                    }
                }
                .padding(.vertical, 6)
            }

            if viewModel.isOnShelf {
                Section {
                    formatPicker
                } header: {
                    Text(viewModel.title.hasSeveralCopies ? "First copy" : "How you have it")
                } footer: {
                    if viewModel.title.hasSeveralCopies {
                        Text("Change the other copies from Copies on the title's screen.")
                    }
                }
            }

            if viewModel.isOnShelf, viewModel.format.isPhysical {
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

            if viewModel.isOnShelf, !viewModel.customFields.isEmpty {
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
                Button(viewModel.isOnShelf ? "Remove from shelf" : "Delete from your history", role: .destructive) {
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
            removeQuestion,
            isPresented: $isConfirmingRemove,
            titleVisibility: .visible
        ) {
            if viewModel.isOnShelf, viewModel.hasHistory {
                // Keeps it in Watched and Reviewed, off the Shelf.
                Button("Keep in My History") {
                    if viewModel.removeFromShelf(keepingHistory: true) { onRemoved() }
                }
                Button("Delete Everything", role: .destructive) {
                    if viewModel.removeFromShelf() { onRemoved() }
                }
            } else {
                Button(viewModel.isOnShelf ? "Remove" : "Delete", role: .destructive) {
                    if viewModel.removeFromShelf() { onRemoved() }
                }
            }
        } message: {
            Text(removeMessage)
        }
    }

    private var removeQuestion: String {
        viewModel.isOnShelf
            ? "Remove \(viewModel.title.title) from your shelf?"
            : "Delete \(viewModel.title.title) from your history?"
    }

    private var removeMessage: String {
        if !viewModel.isOnShelf { return "Its watches and review will be deleted." }
        if viewModel.hasHistory {
            return "Keep it in your history to keep its watches and review in Watched and Reviewed."
        }
        return "It comes off your shelf."
    }

    // MARK: - Sections

    /// Title, type, year, runtime, director, and genres.
    @ViewBuilder
    private var infoFields: some View {
        labeledField("Title", text: $viewModel.name, identifier: "edit.title",
            error: viewModel.nameIsValid ? nil : "A title is needed.")
        Picker("Type", selection: $viewModel.kind) {
            ForEach(TitleKind.allCases) { kind in
                Text(kind.rawValue).tag(kind)
            }
        }
        .pickerStyle(.segmented)
        .padding(.vertical, 4)
        labeledField("Year", text: $viewModel.yearText, identifier: "edit.year", keyboard: .numberPad,
            error: viewModel.yearIsValid ? nil : "Enter a year like 2006.")
        labeledField(viewModel.kind == .tvShow ? "Minutes per episode" : "Runtime in minutes", text: $viewModel.runtimeText,
            identifier: "edit.runtime", keyboard: .numberPad,
            error: viewModel.runtimeIsValid ? nil : "Enter minutes, like 130.")
        labeledField(viewModel.kind == .tvShow ? "Created by" : "Director", text: $viewModel.director, identifier: "edit.director")
        labeledField("Genres, separated by commas", text: $viewModel.genresText, identifier: "edit.genres")
    }

    private func labeledField(
        _ label: String, text: Binding<String>, identifier: String, keyboard: UIKeyboardType = .default, error: String? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(Theme.Fonts.body(13, weight: .semibold))
                .foregroundStyle(Theme.Colors.textMuted)
            TextField(label, text: text)
                .keyboardType(keyboard)
                .accessibilityIdentifier(identifier)
            if let error {
                Text(error)
                    .font(Theme.Fonts.body(13, relativeTo: .footnote))
                    .foregroundStyle(Theme.Colors.error)
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private var formatPicker: some View {
        FlowLayout {
            ForEach(MediaFormat.allCases) { format in
                ChipButton(label: format.label, isOn: viewModel.format == format, size: .small) {
                    viewModel.format = format
                }
            }
        }
        .padding(.vertical, 6)
        if viewModel.format.isPhysical {
            VStack(alignment: .leading, spacing: 10) {
                SectionLabel(text: "Physical format", size: 12)
                PhysicalMediaPicker(selection: $viewModel.physicalMedia)
            }
            .padding(.vertical, 6)
        }
        if viewModel.asksForSeasons {
            VStack(alignment: .leading, spacing: 10) {
                SectionLabel(text: "Seasons you own", size: 12)
                OwnedSeasonsPicker(selection: $viewModel.ownedSeasons, allSeasons: viewModel.seasonNumbers)
            }
            .padding(.vertical, 6)
        }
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
