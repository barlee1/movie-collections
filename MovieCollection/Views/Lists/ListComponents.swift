//
//  ListComponents.swift
//  MovieCollection
//
//  Purpose: Pieces shared by the Lists screens and the rest of the app: the
//  Add to list menu (on the detail screen and the add form), the sheet for
//  making or editing a list, and a list's poster strip.
//  Used in: ListsView, ListDetailView, TitleDetailView, AddTitleView.
//

import SwiftUI

/// A menu of the user's lists with a check on the ones a movie is on.
/// Tapping a list adds the movie (or removes it, for a shelf title).
struct AddToListMenu<Label: View>: View {
    @Environment(AppViewModel.self) private var appModel
    /// A shelf title, or a catalog movie that isn't on the shelf.
    enum Item {
        case title(OwnedTitle)
        case movie(Movie)
    }

    let item: Item
    @ViewBuilder var label: Label
    @State private var isMakingList = false

    var body: some View {
        Menu {
            ForEach(appModel.lists) { list in
                let entry = entry(in: list)
                Button {
                    toggle(list, entry: entry)
                } label: {
                    SwiftUI.Label(list.displayName, systemImage: entry == nil ? "plus" : "checkmark")
                }
            }
            Divider()
            Button("New list…", systemImage: "plus.rectangle.on.rectangle") { isMakingList = true }
        } label: {
            label
        }
        .sheet(isPresented: $isMakingList) {
            ListEditorSheet(list: nil) { name, colorIndex in
                if let list = appModel.addList(named: name, emoji: nil, colorIndex: colorIndex) {
                    toggle(list, entry: nil)
                }
            }
        }
    }

    private func entry(in list: MovieList) -> ListEntry? {
        switch item {
        case .title(let title):
            list.entries.first { $0.ownedTitle === title || ($0.catalogID != nil && $0.catalogID == title.catalogID) }
        case .movie(let movie):
            list.entries.first { $0.catalogID == movie.id }
        }
    }

    private func toggle(_ list: MovieList, entry: ListEntry?) {
        if let entry {
            appModel.removeEntry(entry)
            return
        }
        switch item {
        case .title(let title): appModel.add(title, to: list)
        case .movie(let movie): appModel.add(movie, to: list)
        }
    }
}

/// A label that looks like the app's secondary pill button, for menus
/// (button styles don't apply to a Menu's label).
struct PillMenuLabel: View {
    let text: String
    let systemImage: String
    var height: CGFloat = 42

    var body: some View {
        Label(text, systemImage: systemImage)
            .font(Theme.Fonts.body(15, weight: .bold))
            .foregroundStyle(Theme.Colors.text)
            .padding(.horizontal, 18)
            .frame(height: height)
            .overlay { Capsule().strokeBorder(Theme.Colors.divider, lineWidth: 1.5) }
            .contentShape(.capsule)
    }
}

/// Make a new list, or rename and recolor one.
struct ListEditorSheet: View {
    let list: MovieList?
    /// Gets the name and color index.
    let onSave: (String, Int) -> Void

    @State private var name: String
    @State private var colorIndex: Int
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isNameFocused: Bool

    init(list: MovieList?, onSave: @escaping (String, Int) -> Void) {
        self.list = list
        self.onSave = onSave
        _name = State(initialValue: list?.name ?? "")
        _colorIndex = State(initialValue: list?.colorIndex ?? 0)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    TextField("List name, e.g. Show Babe these movies", text: $name)
                        .pillField()
                        .focused($isNameFocused)
                        .submitLabel(.done)
                        .accessibilityIdentifier("list.name")

                    SectionLabel(text: "Color", size: 12)
                    FlowLayout(spacing: 10) {
                        ForEach(0..<TagPalette.count, id: \.self) { index in
                            Button {
                                colorIndex = index
                            } label: {
                                Circle()
                                    .fill(TagPalette.colors(index).fill)
                                    .frame(width: 34, height: 34)
                                    .overlay {
                                        if colorIndex == index {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 14, weight: .bold))
                                                .foregroundStyle(TagPalette.colors(index).text)
                                        }
                                    }
                                    .frame(width: 44, height: 44)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Color \(index + 1)")
                            .accessibilityAddTraits(colorIndex == index ? .isSelected : [])
                        }
                    }
                }
                .padding(Theme.Spacing.page)
            }
            .foregroundStyle(Theme.Colors.text)
            .background(Theme.Colors.background.ignoresSafeArea())
            .navigationTitle(list == nil ? "New list" : "Edit list")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(name, colorIndex)
                        dismiss()
                    }
                    .disabled(name.trimmed.isEmpty)
                }
            }
            .task { if list == nil { isNameFocused = true } }
        }
        .tint(Theme.Colors.action)
        .presentationDetents([.medium, .large])
    }
}

/// The 4 most recently added posters in a 2 × 2 collage, the shape of one
/// movie poster, on the list's color. Empty spots show the color.
struct ListCollage: View {
    let list: MovieList
    var width: CGFloat = 60

    private var recent: [ListEntry] {
        Array(list.entries.sorted { $0.dateAdded > $1.dateAdded }.prefix(4))
    }

    var body: some View {
        let colors = TagPalette.colors(list.colorIndex)
        let gap: CGFloat = 2
        let tileWidth = (width - gap) / 2
        let tileHeight = tileWidth * 1.5
        let entries = recent
        Grid(horizontalSpacing: gap, verticalSpacing: gap) {
            ForEach(0..<2, id: \.self) { row in
                GridRow {
                    ForEach(0..<2, id: \.self) { column in
                        let index = row * 2 + column
                        Group {
                            if index < entries.count {
                                let entry = entries[index]
                                PosterArt(
                                    title: entry.displayTitle, letter: TitleDisplay.posterLetter(for: entry.displayTitle),
                                    source: .of(entry))
                            } else {
                                colors.fill
                            }
                        }
                        .frame(width: tileWidth, height: tileHeight)
                    }
                }
            }
        }
        .overlay {
            if entries.isEmpty {
                Image(systemName: "list.bullet.rectangle")
                    .font(.system(size: width * 0.3, weight: .semibold))
                    .foregroundStyle(colors.text)
            }
        }
        .background(colors.fill)
        .clipShape(.rect(cornerRadius: Theme.Radius.sm))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.Radius.sm).strokeBorder(colors.text.opacity(0.25))
        }
        .accessibilityHidden(true)
    }
}
