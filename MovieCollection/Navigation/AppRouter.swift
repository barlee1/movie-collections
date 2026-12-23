//
//  AppRouter.swift
//  MovieCollection
//
//  Purpose: Tracks the selected tab and gives each tab its own navigation
//  stack, so back buttons return to the right place within that tab. On
//  iPad the Shelf is a split view, and titles open in its detail column.
//  Used in: RootTabView (owner), any view that navigates.
//

import SwiftData
import SwiftUI

/// Screens that get pushed on top of a tab's root screen.
enum Route: Hashable {
    /// A title's detail screen. `fromTonight` shows the "Tonight's pick"
    /// tag and the "Pick another" button. `fromShelf` zooms it in from the
    /// tapped Shelf poster.
    case titleDetail(PersistentIdentifier, fromTonight: Bool = false, fromShelf: Bool = false)
    /// The user's reviews, opened from Profile, or from a detail screen's
    /// "See Review" scrolled to that title.
    case reviews(highlighting: PersistentIdentifier? = nil)
    /// One of the user's lists (by `MovieList.id`).
    case list(UUID)
    /// An automatic list: everything watched, or everything reviewed.
    case smartList(SmartList)
    /// The full-screen Edit form for a title. `startWithReview` turns the review on.
    case editTitle(PersistentIdentifier, startWithReview: Bool = false)
    /// The "Type it in" form, optionally pre-filled from a catalog movie (by TMDB ID).
    case addTitle(prefill: CatalogKey? = nil)
    /// A movie or show from Discover that isn't in the user's collection yet.
    case moviePreview(CatalogKey)
    /// The Lists screen, pushed (from Profile, or when there's no Lists tab).
    case lists
    /// Scan barcodes on cases with the camera or a photo.
    case scanBarcode
    /// Add titles from a CSV spreadsheet.
    case importSpreadsheet
    /// Bring in ratings and watch dates from a Letterboxd export.
    case importLetterboxd
    case friends
    /// Account, streaming services, data, and About, opened from Profile's gear.
    case settings
    /// Settings › Locations: places a disc can be.
    case manageLocations
    /// Settings › Tags.
    case manageTags
    /// Browse the shelf by title, genre, actor, or tag.
    case browse(BrowseMode = .title)
    /// Every title in one genre.
    case browseGenre(String)
    /// Every title with one actor.
    case browseActor(String)
    /// One tag's titles (by `Tag.id`), where titles can be added or removed.
    case tag(UUID)
    /// Settings › About › Acknowledgments.
    case acknowledgments
    /// Settings › Custom fields: things the user tracks across every title.
    case manageCustomFields
    /// Settings › Family: the people the user watches with.
    case manageFamily
}

@Observable
final class AppRouter {
    var selectedTab: AppTab = .shelf
    private var paths: [AppTab: [Route]] = [:]

    // MARK: iPad split view

    /// True while the Shelf shows as a split view (iPad, wide window). Set by RootTabView.
    var usesSplitDetail = false {
        didSet {
            // Narrowing the window: carry the open title over to the Shelf's stack.
            if oldValue, !usesSplitDetail, let id = splitDetailTitleID {
                paths[.shelf, default: []] += [.titleDetail(id)] + splitDetailPath
                splitDetailTitleID = nil
                splitDetailPath = []
            }
        }
    }
    /// The title in the split view's detail column, or nil for "Pick a title".
    var splitDetailTitleID: PersistentIdentifier?
    /// Screens opened from that title, like Edit.
    var splitDetailPath: [Route] = []

    /// Whether a route opens in the split view's detail column instead of the tab's stack.
    private func opensInSplitDetail(_ route: Route) -> Bool {
        guard usesSplitDetail, selectedTab == .shelf else { return false }
        switch route {
        case .titleDetail: return true
        case .editTitle, .reviews: return splitDetailTitleID != nil
        default: return false
        }
    }

    /// Switches tabs. Like the design, tapping a tab always returns
    /// that tab to its root screen.
    func select(_ tab: AppTab) {
        paths[tab] = []
        selectedTab = tab
    }

    /// Pushes a screen onto the current tab's stack.
    func push(_ route: Route) {
        if opensInSplitDetail(route) {
            if case .titleDetail(let id, _, _) = route {
                splitDetailTitleID = id
                splitDetailPath = []
            } else {
                splitDetailPath.append(route)
            }
            return
        }
        paths[selectedTab, default: []].append(route)
    }

    /// Goes back one screen in the current tab, or `count` screens.
    func pop(_ count: Int = 1) {
        // In the split view, pop the detail column: its screens, then the title itself.
        if usesSplitDetail, selectedTab == .shelf, splitDetailTitleID != nil {
            let fromPath = min(count, splitDetailPath.count)
            splitDetailPath.removeLast(fromPath)
            if count > fromPath { splitDetailTitleID = nil }
            return
        }
        var path = paths[selectedTab, default: []]
        path.removeLast(min(count, path.count))
        paths[selectedTab] = path
    }

    /// Swaps the top screen for another without adding to the back history.
    /// Used by Tonight's "Pick another".
    func replaceTop(with route: Route) {
        if opensInSplitDetail(route) {
            push(route)
            return
        }
        // Work on a copy: reading and writing `paths` in one statement is an
        // exclusive-access violation in Swift.
        var path = paths[selectedTab, default: []]
        if path.isEmpty {
            path.append(route)
        } else {
            path[path.count - 1] = route
        }
        paths[selectedTab] = path
    }

    /// The split view's detail column path.
    var splitDetailPathBinding: Binding<[Route]> {
        Binding(get: { self.splitDetailPath }, set: { self.splitDetailPath = $0 })
    }

    /// The navigation path binding for one tab's NavigationStack.
    func path(for tab: AppTab) -> Binding<[Route]> {
        Binding(
            get: { self.paths[tab, default: []] },
            set: { self.paths[tab] = $0 }
        )
    }
}
