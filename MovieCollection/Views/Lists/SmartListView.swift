//
//  SmartListView.swift
//  MovieCollection
//
//  Purpose: The two automatic lists at the top of the Lists tab, Watched and
//  Reviewed. They fill themselves from the user's watches and reviews, on the
//  shelf or not, and can't be edited by hand: unchecking Watched or deleting
//  the review takes a title off. Nothing is stored, so there's nothing to sync.
//  Used in: ListsView (rows), RootTabView (Route.smartList).
//

import SwiftData
import SwiftUI

/// Which automatic list.
enum SmartList: String, Hashable, CaseIterable, Identifiable {
    case watched
    case reviewed

    var id: String { rawValue }

    var name: String {
        switch self {
        case .watched: "Watched"
        case .reviewed: "Reviewed"
        }
    }

    var systemImage: String {
        switch self {
        case .watched: "checkmark.circle"
        case .reviewed: "star"
        }
    }

    var emptyText: String {
        switch self {
        case .watched: "Nothing yet. Check Watched on any movie, on your shelf or not, and it shows up here."
        case .reviewed: "Nothing yet. Rate or review any movie, on your shelf or not, and it shows up here."
        }
    }

    /// Its titles: most recently watched first, or newest review first.
    @MainActor
    func titles(in appModel: AppViewModel) -> [OwnedTitle] {
        switch self {
        case .watched: appModel.watchedTitles
        case .reviewed: appModel.reviewedTitles
        }
    }
}

struct SmartListView: View {
    let kind: SmartList
    @Environment(AppViewModel.self) private var appModel
    @Environment(AppRouter.self) private var router

    var body: some View {
        let titles = kind.titles(in: appModel)
        List {
            Section {
                BackButton()
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                ScreenHeader(
                    title: kind.name,
                    subtitle: "Automatic. \(titles.count) \(titles.count == 1 ? "title" : "titles"), on your shelf or not.",
                    titleSize: 34
                )
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

            if titles.isEmpty {
                Text(kind.emptyText)
                    .font(Theme.Fonts.body(15))
                    .foregroundStyle(Theme.Colors.textMuted)
                    .listRowBackground(Color.clear)
            } else {
                Section {
                    ForEach(titles) { title in
                        Button {
                            router.push(.titleDetail(title.persistentModelID))
                        } label: {
                            row(for: title)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Theme.Colors.surface)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .readableWidth()
        .themedScreen()
        .accessibilityIdentifier("smartList.\(kind.rawValue)")
    }

    private func row(for title: OwnedTitle) -> some View {
        HStack(spacing: 12) {
            PosterArt(title: title.title, letter: title.posterLetter, source: .of(title))
                .frame(width: 46, height: 66)
                .clipShape(.rect(cornerRadius: Theme.Radius.sm))
            VStack(alignment: .leading, spacing: 4) {
                Text(title.year.map { "\(title.title) (\($0))" } ?? title.title)
                    .font(Theme.Fonts.body(16, weight: .semibold))
                switch kind {
                case .watched:
                    Text(TitleDetailViewModel.watchedLabel(for: title))
                        .font(Theme.Fonts.body(13, relativeTo: .footnote))
                        .foregroundStyle(Theme.Colors.textMuted)
                case .reviewed:
                    if let review = title.review {
                        HStack(spacing: 6) {
                            StarRatingView(rating: review.rating, size: 13)
                            Text(review.date.displayText)
                                .font(Theme.Fonts.body(13, relativeTo: .footnote))
                                .foregroundStyle(Theme.Colors.textMuted)
                        }
                    }
                }
                if !title.isOnShelf {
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
}

#Preview {
    let appModel = AppViewModel.preview()
    NavigationStack {
        SmartListView(kind: .watched)
    }
    .environment(appModel)
    .environment(AppRouter())
    .task { await appModel.start() }
}
