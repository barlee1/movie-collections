//
//  ListDetailView.swift
//  MovieCollection
//
//  Purpose: One list: its movies in the user's order (or A to Z, or by date
//  added), each with a note. Add movies from the shelf or the catalog, drag
//  to reorder, swipe to remove. Shelf titles open their detail screen; movies
//  that aren't on the shelf open a card with "Add to shelf".
//  Used in: RootTabView (Route.list).
//

import SwiftData
import SwiftUI

struct ListDetailView: View {
    let list: MovieList

    @Environment(AppViewModel.self) private var appModel
    @Environment(AppRouter.self) private var router
    @Environment(\.usesWideLayout) private var usesWideLayout
    @State private var sort: Sort = .yourOrder
    @State private var isAddingMovies = false
    @State private var isEditingList = false
    @State private var isConfirmingDelete = false
    @State private var openEntry: ListEntry?

    enum Sort: String, CaseIterable, Identifiable {
        case yourOrder = "Your order"
        case aToZ = "A to Z"
        case dateAdded = "Date added"
        var id: Self { self }
    }

    private var entries: [ListEntry] {
        switch sort {
        case .yourOrder: list.sortedEntries
        case .aToZ:
            list.entries.sorted {
                TitleDisplay.sortKey(for: $0.displayTitle).localizedStandardCompare(TitleDisplay.sortKey(for: $1.displayTitle))
                    == .orderedAscending
            }
        case .dateAdded: list.entries.sorted { $0.dateAdded > $1.dateAdded }
        }
    }

    var body: some View {
        List {
            header

            if entries.isEmpty {
                Text("Nothing here yet. Tap Add movies, or use Add to list on any movie.")
                    .font(Theme.Fonts.body(15))
                    .foregroundStyle(Theme.Colors.textMuted)
                    .listRowBackground(Color.clear)
            }

            Section {
                ForEach(entries) { entry in
                    Button {
                        open(entry)
                    } label: {
                        entryRow(entry)
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Theme.Colors.surface)
                    .swipeActions {
                        Button("Remove", role: .destructive) { appModel.removeEntry(entry) }
                    }
                    // Dragging only makes sense in your own order.
                    .moveDisabled(sort != .yourOrder)
                }
                .onMove(perform: move)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        // The list's default top margin pushed everything too far down.
        .contentMargins(.top, 4, for: .scrollContent)
        .frame(maxWidth: usesWideLayout ? Theme.Layout.wideWidth : Theme.Layout.readableWidth)
        .frame(maxWidth: .infinity)
        // Back and options sit in a bar of their own, outside the list: buttons
        // inside a list row don't each get their own taps.
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .themedScreen()
        .sheet(isPresented: $isAddingMovies) {
            AddMoviesToListSheet(list: list)
        }
        .sheet(isPresented: $isEditingList) {
            ListEditorSheet(list: list) { name, colorIndex in
                appModel.updateList(list, name: name, emoji: nil, colorIndex: colorIndex)
            }
        }
        .sheet(item: $openEntry) { entry in
            ListEntrySheet(entry: entry) { movie in
                appModel.remember(movie)
                router.push(.addTitle(prefill: movie.key))
            }
        }
        .confirmationDialog("Delete \(list.name)?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete List", role: .destructive) {
                router.pop()
                appModel.deleteList(list)
            }
        } message: {
            Text("The movies stay on your shelf. Only this list and its notes go.")
        }
    }

    private var topBar: some View {
        HStack {
            BackButton()
            Spacer()
            Menu {
                Picker("Sort", selection: $sort) {
                    ForEach(Sort.allCases) { Text($0.rawValue).tag($0) }
                }
                Divider()
                Button("Edit list", systemImage: "pencil") { isEditingList = true }
                Button("Delete list", systemImage: "trash", role: .destructive) { isConfirmingDelete = true }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 22))
                    .foregroundStyle(Theme.Colors.text)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Sort and list options")
        }
        .padding(.horizontal, Theme.Spacing.page)
        .frame(maxWidth: usesWideLayout ? Theme.Layout.wideWidth : Theme.Layout.readableWidth)
        .frame(maxWidth: .infinity)
        .background(Theme.Colors.background)
    }

    private var header: some View {
        Section {
            VStack(alignment: .leading, spacing: 14) {
                // The list's color and its newest posters, so each list is recognizable.
                let colors = TagPalette.colors(list.colorIndex)
                HStack(alignment: .center, spacing: 16) {
                    ListCollage(list: list, width: 84)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(list.displayName)
                            .font(Theme.Fonts.heading(28, relativeTo: .largeTitle))
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Text("\(list.entries.count) \(list.entries.count == 1 ? "movie" : "movies")")
                            .font(Theme.Fonts.body(16, relativeTo: .subheadline))
                    }
                    .foregroundStyle(colors.text)
                    Spacer(minLength: 0)
                }
                .padding(14)
                .background(colors.fill, in: .rect(cornerRadius: Theme.Radius.card))
                Button {
                    isAddingMovies = true
                } label: {
                    Label("Add movies", systemImage: "plus")
                }
                .buttonStyle(.pill(.primary, typeface: .body, fontSize: 15, height: 42, fullWidth: false))
                if sort != .yourOrder {
                    Text("Sorted \(sort.rawValue.lowercased())")
                        .font(Theme.Fonts.body(13, relativeTo: .footnote))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
    }

    private func entryRow(_ entry: ListEntry) -> some View {
        HStack(spacing: 12) {
            PosterArt(title: entry.displayTitle, letter: TitleDisplay.posterLetter(for: entry.displayTitle), source: .of(entry))
                .frame(width: 46, height: 66)
                .clipShape(.rect(cornerRadius: Theme.Radius.sm))
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.titleWithYear)
                    .font(Theme.Fonts.body(16, weight: .semibold))
                if !entry.note.isEmpty {
                    Text(entry.note)
                        .font(Theme.Fonts.body(13, relativeTo: .footnote))
                        .foregroundStyle(Theme.Colors.textMuted)
                        .lineLimit(2)
                }
                if let title = entry.ownedTitle, title.isOnShelf {
                    TagView(text: title.locationLabel, style: title.format.tagStyle, systemImage: title.formatSystemImage)
                } else {
                    Text("Not on your shelf")
                        .font(Theme.Fonts.body(12, relativeTo: .caption))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.Colors.textMuted)
        }
        .padding(.vertical, 4)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private func open(_ entry: ListEntry) {
        if let title = entry.ownedTitle {
            router.push(.titleDetail(title.persistentModelID))
        } else {
            openEntry = entry
        }
    }

    private func move(_ source: IndexSet, _ destination: Int) {
        var ordered = list.sortedEntries
        ordered.move(fromOffsets: source, toOffset: destination)
        appModel.reorderEntries(ordered)
    }
}

// MARK: - A movie that isn't on the shelf

/// A list movie that isn't on the shelf: its poster, a note, and Add to shelf.
private struct ListEntrySheet: View {
    let entry: ListEntry
    let onAddToShelf: (Movie) -> Void

    @Environment(AppViewModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var note: String

    init(entry: ListEntry, onAddToShelf: @escaping (Movie) -> Void) {
        self.entry = entry
        self.onAddToShelf = onAddToShelf
        _note = State(initialValue: entry.note)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .top, spacing: 16) {
                        PosterArt(
                            title: entry.displayTitle, letter: TitleDisplay.posterLetter(for: entry.displayTitle),
                            source: .of(entry, width: .detail)
                        )
                        .frame(width: 110, height: 165)
                        .clipShape(.rect(cornerRadius: Theme.Radius.md))
                        VStack(alignment: .leading, spacing: 6) {
                            Text(entry.titleWithYear)
                                .font(Theme.Fonts.heading(22, relativeTo: .title2))
                            Text("Not on your shelf yet")
                                .font(Theme.Fonts.body(14, relativeTo: .subheadline))
                                .foregroundStyle(Theme.Colors.textMuted)
                            if let movie {
                                Text(movie.overview)
                                    .font(Theme.Fonts.body(14, relativeTo: .subheadline))
                                    .lineLimit(6)
                            }
                        }
                    }
                    TextField("Note, e.g. Babe will love the ending", text: $note, axis: .vertical)
                        .lineLimit(1...4)
                        .pillField()
                    if let movie {
                        Button("Add to shelf") {
                            dismiss()
                            onAddToShelf(movie)
                        }
                        .buttonStyle(.pill(.primary, fontSize: 16, height: 50))
                    }
                }
                .padding(Theme.Spacing.page)
            }
            .foregroundStyle(Theme.Colors.text)
            .background(Theme.Colors.background.ignoresSafeArea())
            .navigationTitle(entry.list?.name ?? "List")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        if note.trimmed != entry.note { appModel.updateNote(note, on: entry) }
                        dismiss()
                    }
                }
            }
        }
        .tint(Theme.Colors.action)
        .presentationDetents([.medium, .large])
    }

    /// The catalog movie, from this session's lookups or a snapshot of the entry.
    private var movie: Movie? {
        guard let id = entry.catalogID else { return nil }
        return appModel.movie(withID: id, kind: entry.kind)
            ?? Movie(
                id: id, imdbID: nil, title: entry.title, genres: [], overview: "", year: entry.year, runtime: nil,
                director: "", cast: [], filmRating: nil, isSummary: true, posterPath: entry.posterPath, kind: entry.kind)
    }
}

// MARK: - Adding movies

/// Search the shelf and the catalog, and add movies to a list.
private struct AddMoviesToListSheet: View {
    let list: MovieList

    @Environment(AppViewModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var catalogResults: [Movie] = []

    var body: some View {
        NavigationStack {
            List {
                if !shelfMatches.isEmpty {
                    Section("On your shelf") {
                        ForEach(shelfMatches) { title in
                            row(
                                name: title.title, year: title.year, source: .of(title),
                                isAdded: list.entries.contains { $0.ownedTitle === title }
                            ) {
                                appModel.add(title, to: list)
                            }
                        }
                    }
                }
                if !catalogMatches.isEmpty {
                    Section("Other movies and shows") {
                        ForEach(catalogMatches, id: \.key) { movie in
                            row(
                                name: movie.title, year: movie.year, tag: movie.kindTag, source: .of(movie),
                                isAdded: list.entries.contains { $0.catalogKey == movie.key }
                            ) {
                                appModel.remember(movie)
                                appModel.add(movie, to: list)
                            }
                        }
                    }
                }
                if query.trimmed.count >= 2 && shelfMatches.isEmpty && catalogMatches.isEmpty {
                    Text("No matches.")
                        .foregroundStyle(Theme.Colors.textMuted)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.Colors.background.ignoresSafeArea())
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search movies and shows")
            .task(id: query) {
                // A short pause so each keystroke doesn't start a search.
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                catalogResults = await appModel.searchMovies(query, limit: 12)
            }
            .navigationTitle("Add to \(list.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .tint(Theme.Colors.action)
    }

    private var shelfMatches: [OwnedTitle] {
        let search = query.trimmed
        guard search.count >= 2 else { return [] }
        return Array(appModel.titles.filter { $0.title.localizedStandardContains(search) }.prefix(8))
    }

    /// Catalog results that aren't already on the shelf (those are listed above).
    private var catalogMatches: [Movie] {
        catalogResults.filter { !appModel.isOnShelf(catalogID: $0.id, kind: $0.kind) }
    }

    private func row(
        name: String, year: Int?, tag: String? = nil, source: PosterSource, isAdded: Bool, add: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 12) {
            PosterArt(title: name, letter: TitleDisplay.posterLetter(for: name), source: source)
                .frame(width: 34, height: 48)
                .clipShape(.rect(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(Theme.Fonts.body(16, weight: .semibold))
                let detail = [tag, year.map(String.init)].compactMap { $0 }.joined(separator: " · ")
                if !detail.isEmpty {
                    Text(detail)
                        .font(Theme.Fonts.body(13, relativeTo: .footnote))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
            }
            Spacer()
            if isAdded {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(Theme.Colors.action)
                    .accessibilityLabel("Added")
            } else {
                Button(action: add) {
                    Image(systemName: "plus.circle")
                        .font(.system(size: 22))
                        .foregroundStyle(Theme.Colors.action)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add \(name)")
            }
        }
        .listRowBackground(Theme.Colors.surface)
    }
}

#Preview {
    @Previewable @State var appModel = AppViewModel.preview()
    NavigationStack {
        if let list = appModel.lists.first {
            ListDetailView(list: list)
        }
    }
    .environment(appModel)
    .environment(AppRouter())
    .task {
        await appModel.start()
        if let list = appModel.lists.first {
            for title in appModel.titles.prefix(4) { appModel.add(title, to: list) }
        }
    }
}
