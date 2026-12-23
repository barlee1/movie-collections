//
//  OrganizingFields.swift
//  MovieCollection
//
//  Purpose: Form pieces shared by the add form and the edit sheet: where a
//  disc is (with who borrowed it, since when, and an optional due-back date
//  when it's loaned out), a title's tags, and which kind of physical copy it
//  is (DVD, Blu-ray, VHS, or Other).
//  Used in: AddTitleView, EditTitleView, MoveDiscSheet.
//

import SwiftUI

/// Chips for every location, plus "who has it", "since", and an optional
/// "due back" date when Loaned out is picked.
struct DiscLocationPicker: View {
    let locations: [StorageLocation]
    @Binding var selection: StorageLocation?
    @Binding var loanedTo: String
    @Binding var loanedOn: Date
    /// When it should come back, or nil for no date.
    @Binding var dueBack: Date?
    /// Puts the cursor in "Who has it?" right away, for the detail screen's Loan out.
    var focusesBorrower = false
    @FocusState private var isBorrowerFocused: Bool

    /// A new due date starts two weeks out.
    static let defaultLoanDays = 14

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: "Where it is", size: 12)
            FlowLayout {
                ForEach(locations) { location in
                    ChipButton(label: location.name, isOn: selection === location, size: .small) {
                        selection = location
                    }
                }
            }
            if selection?.role == .loanedOut {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("Who has it? e.g. Sam", text: $loanedTo)
                        .pillField()
                        .textContentType(.name)
                        .accessibilityIdentifier("location.loanedTo")
                        .focused($isBorrowerFocused)
                        .task { if focusesBorrower, loanedTo.isEmpty { isBorrowerFocused = true } }
                    DateRow(label: "Since", selection: $loanedOn, latest: .now)
                    Toggle("Due back", isOn: hasDueDate)
                        .font(Theme.Fonts.body(16))
                        .tint(Theme.Colors.action)
                    if let due = dueBack {
                        DateRow(
                            label: "Due back on",
                            selection: Binding(get: { due }, set: { dueBack = $0 }),
                            earliest: Calendar.current.startOfDay(for: .now)
                        )
                        hint("You'll get a reminder that morning to ask for it back.")
                    }
                }
                .padding(.top, 4)
                .transition(.opacity)
            }
            // Short enough for one line, so iOS doesn't balance it into a narrow-looking block.
            hint("Add your own places in Settings › Locations.")
        }
        // Fill the column, so the hints wrap at its edge rather than at the chips' width.
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.snappy, value: selection?.role)
        .animation(.snappy, value: dueBack == nil)
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(Theme.Fonts.body(12, relativeTo: .caption))
            .foregroundStyle(Theme.Colors.textMuted)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var hasDueDate: Binding<Bool> {
        Binding(
            get: { dueBack != nil },
            set: { isOn in
                dueBack = isOn ? Calendar.current.date(byAdding: .day, value: Self.defaultLoanDays, to: .now) : nil
            }
        )
    }
}

/// A title's tags as chips, with a button that opens the tag picker.
struct TagsField: View {
    @Binding var tags: [Tag]
    @State private var isPicking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: "Tags", size: 12)
            FlowLayout(spacing: 6) {
                ForEach(tags) { tag in
                    UserTagChip(tag: tag)
                }
                Button(tags.isEmpty ? "Add tags" : "Edit tags") { isPicking = true }
                    .buttonStyle(.pill(.secondary, typeface: .body, fontSize: 14, height: 32, fullWidth: false))
            }
        }
        .sheet(isPresented: $isPicking) {
            TagPickerSheet(selected: tags) { tags = $0 }
        }
    }
}

#Preview("Where it is, loaned out") {
    @Previewable @State var appModel = AppViewModel.preview()
    @Previewable @State var selection: StorageLocation?
    @Previewable @State var loanedTo = "Sam"
    @Previewable @State var loanedOn = Date.now
    @Previewable @State var dueBack: Date? = Calendar.current.date(byAdding: .day, value: 14, to: .now)
    ScrollView {
        DiscLocationPicker(
            locations: appModel.locations, selection: $selection, loanedTo: $loanedTo, loanedOn: $loanedOn,
            dueBack: $dueBack)
            .padding(Theme.Spacing.page)
    }
    .themedScreen()
    .task {
        await appModel.start()
        selection = appModel.location(.loanedOut)
    }
}

// MARK: - Physical format

/// Chips for which kind of physical copy: DVD, Blu-ray, 4K, VHS, or Other.
struct PhysicalMediaPicker: View {
    @Binding var selection: PhysicalMedia

    var body: some View {
        FlowLayout {
            ForEach(PhysicalMedia.allCases) { media in
                ChipButton(label: media.rawValue, isOn: selection == media, size: .small) {
                    selection = media
                }
                .accessibilityIdentifier("physicalMedia.\(media.rawValue)")
            }
        }
    }
}
