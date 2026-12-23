//
//  DiscoverActions.swift
//  MovieCollection
//
//  Purpose: The quick actions under every Discover card, so nothing needs a
//  detail screen: Watched (one tap; Undo appears at the bottom of Discover),
//  Review, Add to list, and Add to shelf (asks for a format, seasons for
//  shows, and offers another copy if it's already there). Filled icons show
//  what the user already has.
//  Used in: DiscoverCard, MoviePreviewView.
//

import SwiftUI

struct DiscoverActions: View {
    let movie: Movie
    let viewModel: DiscoverViewModel
    /// Shows open their detail screen (with the season grid) for Watched.
    var onOpenShow: (OwnedTitle) -> Void = { _ in }
    /// Called after Add to shelf, with the title (new, or the one a copy was added to).
    var onAdded: (OwnedTitle) -> Void = { _ in }

    @Environment(AppViewModel.self) private var appModel
    @State private var isReviewing = false
    @State private var isAddingToShelf = false
    @State private var duplicate: DuplicateFinder.Match?
    @State private var pendingCopy = CopyDraft()

    var body: some View {
        let state = viewModel.state(for: movie)
        HStack(spacing: 8) {
            actionButton(
                state.isWatched ? "Watched" : "Watched", systemImage: state.isWatched ? "checkmark.circle.fill" : "checkmark.circle",
                isOn: state.isWatched, identifier: "discover.watched"
            ) {
                if movie.kind == .tvShow, let title = viewModel.historyTitle(for: movie) {
                    onOpenShow(title)
                } else {
                    viewModel.markWatched(movie)
                }
            }
            actionButton(
                "Review", systemImage: state.isReviewed ? "star.fill" : "star", isOn: state.isReviewed,
                identifier: "discover.review"
            ) { isReviewing = true }
            AddToListMenu(item: .movie(movie)) {
                actionLabel("List", systemImage: state.isOnList ? "list.bullet.rectangle.fill" : "list.bullet.rectangle", isOn: state.isOnList)
            }
            .accessibilityLabel(state.isOnList ? "On a list" : "Add to list")
            actionButton(
                state.isOnShelf ? "On shelf" : "Shelf", systemImage: state.isOnShelf ? "books.vertical.fill" : "plus.rectangle.on.rectangle",
                isOn: state.isOnShelf, identifier: "discover.addToShelf"
            ) { isAddingToShelf = true }
        }
        .sheet(isPresented: $isReviewing) {
            let review = appModel.existingTitle(for: movie)?.review
            ReviewNoteSheet(titleName: movie.title, rating: review?.rating ?? 3, note: review?.text ?? "") { rating, note in
                _ = appModel.review(movie, rating: rating, text: note)
            }
        }
        .sheet(isPresented: $isAddingToShelf) {
            CopyEditorSheet(
                titleName: movie.title, copy: nil,
                allSeasons: movie.kind == .tvShow ? movie.trackedSeasons.map(\.number) : nil,
                locations: appModel.locations, heading: "Add to shelf", saveLabel: "Add"
            ) { draft in
                pendingCopy = draft
                Task {
                    switch await viewModel.addToShelf(movie, copy: draft) {
                    case .added(let title): onAdded(title)
                    case .duplicate(let match): duplicate = match
                    case .failed: break
                    }
                }
            }
        }
        .duplicatePrompt(
            $duplicate, copyName: pendingCopy.name,
            onAddCopy: { existing in
                if appModel.addCopy(pendingCopy, to: existing) != nil { onAdded(existing) }
            },
            onOpen: { existing in onAdded(existing) }
        )
    }

    private func actionButton(
        _ label: String, systemImage: String, isOn: Bool, identifier: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            actionLabel(label, systemImage: systemImage, isOn: isOn)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }

    private func actionLabel(_ label: String, systemImage: String, isOn: Bool) -> some View {
        VStack(spacing: 3) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .semibold))
            Text(label)
                .font(Theme.Fonts.body(11, weight: .semibold, relativeTo: .caption2))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(isOn ? Theme.Colors.action : Theme.Colors.link)
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(.rect)
    }
}
