//
//  BrowseView.swift
//  MovieCollection
//
//  Purpose: Browse the shelf by title (A to Z with a letter index), genre,
//  actor, or tag. Picking a genre, actor, or tag opens its titles.
//  Used in: RootTabView (Route.browse), opened from the Shelf's Browse button.
//

import SwiftData
import SwiftUI

struct BrowseView: View {
    @Environment(AppRouter.self) private var router
    @State private var viewModel: BrowseViewModel

    init(appModel: AppViewModel, mode: BrowseMode) {
        _viewModel = State(initialValue: BrowseViewModel(appModel: appModel, mode: mode))
    }

    var body: some View {
        @Bindable var viewModel = viewModel

        List {
            Section {
                Picker("Browse by", selection: $viewModel.mode) {
                    ForEach(BrowseMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                .accessibilityIdentifier("browse.mode")
            }

            switch viewModel.mode {
            case .title: titleSections
            case .genre: groupRows(viewModel.genres, empty: "No genres yet.") { .browseGenre($0) }
            case .actor: groupRows(viewModel.actors, empty: "No actors yet.") { .browseActor($0) }
            case .tag: tagRows
            }
        }
        .listSectionIndexVisibility(viewModel.mode == .title ? .visible : .hidden)
        .searchable(text: $viewModel.query, prompt: searchPrompt)
        .readableWidth()
        .scrollContentBackground(.hidden)
        .background(Theme.Colors.background.ignoresSafeArea())
        .foregroundStyle(Theme.Colors.text)
        .tint(Theme.Colors.action)
        .navigationTitle("Browse")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var searchPrompt: String {
        switch viewModel.mode {
        case .title: "Filter titles"
        case .genre: "Find a genre"
        case .actor: "Find an actor"
        case .tag: "Find a tag"
        }
    }

    // MARK: - Title

    /// A to Z sections with the letter index down the side.
    @ViewBuilder
    private var titleSections: some View {
        let sections = viewModel.letterSections.compactMap { section -> BrowseGroup? in
            let query = viewModel.query.trimmed
            guard !query.isEmpty else { return section }
            let titles = section.titles.filter { $0.title.localizedStandardContains(query) }
            return titles.isEmpty ? nil : BrowseGroup(name: section.name, titles: titles)
        }
        if sections.isEmpty {
            emptyRow("No titles yet. Add some from the Add tab.")
        }
        ForEach(sections) { section in
            Section {
                ForEach(section.titles) { title in
                    Button {
                        router.push(.titleDetail(title.persistentModelID))
                    } label: {
                        BrowseTitleRow(title: title)
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text(section.name)
                    .font(Theme.Fonts.heading(18, relativeTo: .headline))
                    .foregroundStyle(Theme.Colors.text)
            }
            .sectionIndexLabel(section.name)
        }
    }

    // MARK: - Genre and actor

    @ViewBuilder
    private func groupRows(_ groups: [BrowseGroup], empty: String, route: @escaping (String) -> Route) -> some View {
        Section {
            if groups.isEmpty { emptyRow(empty) }
            ForEach(groups) { group in
                Button {
                    router.push(route(group.name))
                } label: {
                    BrowseGroupRow(name: group.name, count: group.titles.count, posters: Array(group.titles.prefix(3)))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Tag

    @ViewBuilder
    private var tagRows: some View {
        Section {
            if viewModel.tags.isEmpty { emptyRow("No tags yet. Add one from a title, or in Settings › Tags.") }
            ForEach(viewModel.tags, id: \.tag.id) { item in
                Button {
                    router.push(.tag(item.tag.id))
                } label: {
                    HStack {
                        UserTagChip(tag: item.tag)
                        Spacer()
                        CountText(count: item.count)
                    }
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func emptyRow(_ text: String) -> some View {
        Text(text)
            .font(Theme.Fonts.body(15))
            .foregroundStyle(Theme.Colors.textMuted)
    }
}

// MARK: - Rows

/// A small poster, the title, and its year and format.
struct BrowseTitleRow: View {
    let title: OwnedTitle

    var body: some View {
        HStack(spacing: 12) {
            PosterArt(title: title.title, letter: title.posterLetter, source: .of(title))
                .frame(width: 40, height: 60)
                .clipShape(.rect(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 2) {
                Text(title.title)
                    .font(Theme.Fonts.body(16, weight: .semibold))
                Text(ShelfViewModel.meta(for: title))
                    .font(Theme.Fonts.body(14, relativeTo: .subheadline))
                    .foregroundStyle(Theme.Colors.textMuted)
            }
            Spacer(minLength: 0)
            if title.isWatched {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Theme.Colors.action)
                    .accessibilityLabel("Watched")
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// A genre or actor: its name, up to three posters, and how many titles.
private struct BrowseGroupRow: View {
    let name: String
    let count: Int
    let posters: [OwnedTitle]

    var body: some View {
        HStack(spacing: 12) {
            Text(name)
                .font(Theme.Fonts.body(16, weight: .semibold))
            Spacer(minLength: 8)
            HStack(spacing: -10) {
                ForEach(posters) { title in
                    PosterArt(title: title.title, letter: title.posterLetter, source: .of(title))
                        .frame(width: 26, height: 39)
                        .clipShape(.rect(cornerRadius: 4))
                        .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.Colors.background, lineWidth: 1.5) }
                }
            }
            .accessibilityHidden(true)
            CountText(count: count)
        }
        .frame(minHeight: 48)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// "3 titles" with a chevron.
private struct CountText: View {
    let count: Int

    var body: some View {
        HStack(spacing: 6) {
            Text("\(count) \(count == 1 ? "title" : "titles")")
                .font(Theme.Fonts.body(14, relativeTo: .subheadline))
                .foregroundStyle(Theme.Colors.textMuted)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.Colors.textMuted)
                .accessibilityHidden(true)
        }
    }
}

#Preview {
    let appModel = AppViewModel.preview()
    NavigationStack {
        BrowseView(appModel: appModel, mode: .title)
    }
    .environment(appModel)
    .environment(AppRouter())
    .task { await appModel.start() }
}
