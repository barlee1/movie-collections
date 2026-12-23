//
//  BrowseGroupViews.swift
//  MovieCollection
//
//  Purpose: The titles in one genre or by one actor (a poster grid), and one
//  tag's screen, where titles can be added to or taken off the tag, and the
//  tag renamed, recolored, merged, or deleted.
//  Used in: RootTabView (Route.browseGenre, .browseActor, .tag), from Browse
//  and Settings › Tags.
//

import SwiftData
import SwiftUI

/// Every title in one genre, or with one actor.
struct BrowseGroupView: View {
    enum Kind {
        case genre, actor
    }

    let kind: Kind
    let name: String
    @Environment(AppViewModel.self) private var appModel
    @Environment(AppRouter.self) private var router
    @Environment(\.usesWideLayout) private var usesWideLayout

    private var titles: [OwnedTitle] {
        let groups = kind == .genre ? BrowseViewModel.genres(appModel.titles) : BrowseViewModel.actors(appModel.titles)
        return groups.first { $0.name == name }?.titles ?? []
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("\(titles.count) \(titles.count == 1 ? "title" : "titles")")
                    .font(Theme.Fonts.body(15, relativeTo: .subheadline))
                    .foregroundStyle(Theme.Colors.textMuted)
                TitlePosterGrid(titles: titles)
            }
            .padding(.horizontal, Theme.Spacing.page)
            .padding(.vertical, 12)
            .readableWidth(Theme.Layout.wideWidth)
        }
        .themedScreen(showsNavigationBar: true)
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.large)
    }
}

/// A grid of shelf posters; tapping one opens its details.
struct TitlePosterGrid: View {
    let titles: [OwnedTitle]
    @Environment(AppRouter.self) private var router
    @Environment(\.usesWideLayout) private var usesWideLayout

    private var columns: [GridItem] {
        usesWideLayout
            ? [GridItem(.adaptive(minimum: 180, maximum: 260), spacing: 18)]
            : [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 14)]
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: 14) {
            ForEach(titles) { title in
                Button {
                    router.push(.titleDetail(title.persistentModelID))
                } label: {
                    ShelfPosterCard(
                        title: title.title,
                        letter: title.posterLetter,
                        meta: ShelfViewModel.meta(for: title),
                        format: title.bestCopy.format,
                        isWatched: title.isWatched,
                        poster: .of(title),
                        formatName: title.copySummary,
                        titleSize: usesWideLayout ? 22 : 20
                    )
                }
                .buttonStyle(.pressableCard)
            }
        }
    }
}

// MARK: - A tag's screen

/// One tag: its titles, with Add titles and swipe-to-remove, plus Edit for
/// the tag itself. This is the "other way round" from picking a title's tags.
struct TagDetailView: View {
    let tagID: UUID
    @Environment(AppViewModel.self) private var appModel
    @Environment(AppRouter.self) private var router
    @State private var isPickingTitles = false
    @State private var isEditingTag = false

    private var tag: Tag? { appModel.tags.first { $0.id == tagID } }

    var body: some View {
        Group {
            if let tag {
                content(for: tag)
            } else {
                // Deleted from the Edit sheet.
                ContentUnavailableView("Tag deleted", systemImage: "tag.slash")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.Colors.background.ignoresSafeArea())
        .foregroundStyle(Theme.Colors.text)
        .tint(Theme.Colors.action)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func content(for tag: Tag) -> some View {
        let titles = ShelfViewModel.sorted(tag.titles, by: .aToZ)
        return List {
            Section {
                HStack {
                    UserTagChip(tag: tag)
                    Spacer()
                    Text("\(titles.count) \(titles.count == 1 ? "title" : "titles")")
                        .font(Theme.Fonts.body(14, relativeTo: .subheadline))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
                Button {
                    isPickingTitles = true
                } label: {
                    Label("Add or remove titles", systemImage: "plus.circle")
                        .font(Theme.Fonts.body(16, weight: .semibold))
                        .foregroundStyle(Theme.Colors.link)
                        .frame(minHeight: 44)
                }
                .accessibilityIdentifier("tag.pickTitles")
            }

            Section {
                if titles.isEmpty {
                    Text("No titles have this tag yet.")
                        .font(Theme.Fonts.body(15))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
                ForEach(titles) { title in
                    Button {
                        router.push(.titleDetail(title.persistentModelID))
                    } label: {
                        BrowseTitleRow(title: title)
                    }
                    .buttonStyle(.plain)
                    .swipeActions {
                        Button("Remove", systemImage: "tag.slash", role: .destructive) {
                            appModel.removeTag(tag, from: title)
                        }
                    }
                }
            }
        }
        .readableWidth()
        .navigationTitle(tag.name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { isEditingTag = true }
            }
        }
        .sheet(isPresented: $isPickingTitles) {
            TagTitlesPicker(tag: tag)
        }
        .sheet(isPresented: $isEditingTag) {
            EditTagSheet(tag: tag)
        }
    }
}

/// Checks every shelf title that should have the tag. Saved with Done.
private struct TagTitlesPicker: View {
    let tag: Tag
    @Environment(AppViewModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<PersistentIdentifier>
    @State private var query = ""

    init(tag: Tag) {
        self.tag = tag
        _selected = State(initialValue: Set(tag.titles.map(\.persistentModelID)))
    }

    private var titles: [OwnedTitle] {
        let all = ShelfViewModel.sorted(appModel.titles, by: .aToZ)
        let search = query.trimmed
        return search.isEmpty ? all : all.filter { $0.title.localizedStandardContains(search) }
    }

    var body: some View {
        NavigationStack {
            List(titles) { title in
                Button {
                    if selected.contains(title.persistentModelID) {
                        selected.remove(title.persistentModelID)
                    } else {
                        selected.insert(title.persistentModelID)
                    }
                } label: {
                    HStack {
                        BrowseTitleRow(title: title)
                        Image(systemName: selected.contains(title.persistentModelID) ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 22))
                            .foregroundStyle(
                                selected.contains(title.persistentModelID) ? Theme.Colors.action : Theme.Colors.textMuted)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected.contains(title.persistentModelID) ? .isSelected : [])
            }
            .searchable(text: $query, prompt: "Find a title")
            .scrollContentBackground(.hidden)
            .background(Theme.Colors.background.ignoresSafeArea())
            .foregroundStyle(Theme.Colors.text)
            .navigationTitle("Titles tagged \(tag.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        appModel.setTitles(appModel.titles.filter { selected.contains($0.persistentModelID) }, for: tag)
                        dismiss()
                    }
                }
            }
        }
        .tint(Theme.Colors.action)
    }
}
