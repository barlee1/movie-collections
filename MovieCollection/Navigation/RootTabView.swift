//
//  RootTabView.swift
//  MovieCollection
//
//  Purpose: The app shell. Each tab keeps its own NavigationStack (so its
//  screens and scroll position survive tab switches), the system tab bar is
//  hidden, and the design's custom navBar sits at the bottom. On iPad (a
//  window that's roomy both ways) a sidebar replaces the bottom bar and
//  everything is drawn larger, two text sizes up from the person's setting.
//  Used in: ContentView.
//

import SwiftUI

struct RootTabView: View {
    @Environment(AppRouter.self) private var router
    private let appModel: AppViewModel
    /// Shared by the Tonight tab and the detail screen's "Pick another".
    @State private var tonight: TonightViewModel
    @State private var isKeyboardVisible = false
    /// Shared by shelf posters and the detail screen for the zoom transition.
    @Namespace private var cardZoomNamespace

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// iPad full screen or a large window. iPhones in landscape are wide but
    /// short, so they keep the phone layout.
    private var usesWideLayout: Bool {
        horizontalSizeClass == .regular && verticalSizeClass == .regular
    }

    init(appModel: AppViewModel) {
        self.appModel = appModel
        _tonight = State(initialValue: TonightViewModel(appModel: appModel))
    }

    var body: some View {
        @Bindable var router = router

        // The bar is stacked under the tabs (not floated over them), so screen
        // content, overlays, and bottom bars always end above it. On iPad the
        // sidebar sits beside them instead. AnyLayout keeps the tabs (and their
        // navigation) intact when a window is resized between the two.
        let layout = usesWideLayout ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
        layout {
            if usesWideLayout {
                SideBar(selectedTab: router.selectedTab) { tab in
                    router.select(tab)
                }
            }
            TabView(selection: $router.selectedTab) {
                ForEach(AppTab.allCases) { tab in
                    NavigationStack(path: router.path(for: tab)) {
                        rootScreen(for: tab)
                            .navigationDestination(for: Route.self, destination: destination)
                    }
                    .toolbarVisibility(.hidden, for: .tabBar)
                    .tag(tab)
                }
            }
            // Hidden while typing so the keyboard gets the room, like most iOS apps.
            if !usesWideLayout, !isKeyboardVisible {
                navBar(selectedTab: router.selectedTab) { tab in
                    router.select(tab)
                }
            }
        }
        .environment(tonight)
        .environment(\.cardZoomNamespace, cardZoomNamespace)
        .environment(\.usesWideLayout, usesWideLayout)
        // Bigger on iPad, starting from the person's own text size.
        .environment(\.dynamicTypeSize, usesWideLayout ? dynamicTypeSize.larger(by: 2) : dynamicTypeSize)
        .task {
            for await _ in NotificationCenter.default.notifications(named: UIResponder.keyboardWillShowNotification).map({ _ in () }) {
                isKeyboardVisible = true
            }
        }
        .task {
            for await _ in NotificationCenter.default.notifications(named: UIResponder.keyboardWillHideNotification).map({ _ in () }) {
                isKeyboardVisible = false
            }
        }
    }

    @ViewBuilder
    private func rootScreen(for tab: AppTab) -> some View {
        switch tab {
        case .shelf: ShelfView(appModel: appModel)
        case .tonight: TonightView()
        case .add: AddFilmsView()
        case .lists: ListsView()
        case .profile: ProfileView()
        }
    }

    @ViewBuilder
    private func destination(for route: Route) -> some View {
        switch route {
        case .titleDetail(let id, let fromTonight, let fromShelf):
            TitleDetailView(titleID: id, fromTonight: fromTonight, appModel: appModel)
                // A new identity per title, so "Pick another" builds a fresh screen.
                .id(id)
                // Only the Shelf's posters are zoom sources.
                .cardZoomTransition(sourceID: id, in: fromShelf ? cardZoomNamespace : nil)
        case .editTitle(let id, let startWithReview):
            if let title = appModel.title(with: id) {
                EditTitleView(title: title, appModel: appModel, startWithReview: startWithReview) {
                    // Removed from the shelf: leave Edit and the title's detail screen.
                    router.pop(2)
                }
            }
        case .list(let id):
            if let list = appModel.lists.first(where: { $0.id == id }) {
                ListDetailView(list: list)
            }
        case .reviews(let highlightedID):
            ReviewsView(highlightedTitleID: highlightedID, isPushed: true)
        case .addTitle(let prefillMovieID):
            AddTitleView(
                appModel: appModel,
                prefill: prefillMovieID.flatMap(appModel.movie(withID:))
            )
        case .scanCover:
            ScanCoverView(appModel: appModel)
        case .importSpreadsheet:
            SpreadsheetImportView(appModel: appModel)
        case .importLetterboxd:
            LetterboxdImportView(appModel: appModel)
        case .settings:
            SettingsView()
        case .manageLocations:
            ManageLocationsView()
        case .manageTags:
            ManageTagsView()
        case .manageCustomFields:
            ManageCustomFieldsView()
        case .manageFamily:
            ManageFamilyView()
        case .friends:
            // Following friends needs a profile, so guests sign in first.
            if appModel.isGuest {
                SignInView(appModel: appModel, reason: "Sign in to see what your friends are watching.", showsBackButton: true)
            } else {
                FriendsView()
            }
        }
    }
}

#Preview {
    let appModel = AppViewModel.preview()
    RootTabView(appModel: appModel)
        .environment(appModel)
        .environment(AppRouter())
        .task { await appModel.start() }
}
