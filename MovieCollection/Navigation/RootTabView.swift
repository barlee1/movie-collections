//
//  RootTabView.swift
//  MovieCollection
//
//  Purpose: The app shell. Each tab keeps its own NavigationStack (so its
//  screens and scroll position survive tab switches), the system tab bar is
//  hidden, and the design's custom navBar sits at the bottom. On iPad (a
//  window that's roomy both ways) it's a NavigationSplitView instead: the
//  sidebar, then the tab's screen, and for the Shelf a third column with the
//  picked title's details. Narrow windows (Split View, Slide Over) switch
//  back to the phone layout. Everything on iPad is drawn larger, two text
//  sizes up from the person's setting.
//  Used in: ContentView.
//

import SwiftUI

struct RootTabView: View {
    @Environment(AppRouter.self) private var router
    private let appModel: AppViewModel
    /// Shared by the Tonight tab and the detail screen's "Pick another".
    @State private var tonight: TonightViewModel
    @State private var isKeyboardVisible = false
    /// iPad: which split view columns show. Starts with all of them.
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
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
        Group {
            if usesWideLayout {
                splitView
            } else {
                phoneLayout
            }
        }
        .onChange(of: usesWideLayout, initial: true) { _, wide in
            router.usesSplitDetail = wide && router.selectedTab == .shelf
        }
        .onChange(of: router.selectedTab) { _, tab in
            router.usesSplitDetail = usesWideLayout && tab == .shelf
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

    // MARK: - Layouts

    /// iPhone (and narrow iPad windows): each tab's stack, with the bar stacked
    /// under the tabs (not floated over them), so screen content, overlays, and
    /// bottom bars always end above it.
    private var phoneLayout: some View {
        @Bindable var router = router
        return VStack(spacing: 0) {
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
            if !isKeyboardVisible {
                navBar(selectedTab: router.selectedTab) { tab in
                    router.select(tab)
                }
            }
        }
    }

    /// iPad: a split view. The Shelf gets three columns (sidebar, shelf, and the
    /// picked title); every other tab gets two (sidebar and the tab's screen).
    @ViewBuilder
    private var splitView: some View {
        if router.selectedTab == .shelf {
            NavigationSplitView(columnVisibility: $columnVisibility) {
                sidebar
            } content: {
                tabStack(for: .shelf)
                    // A narrower column, so the shelf uses its phone-sized posters (two across).
                    .environment(\.usesWideLayout, false)
                    .navigationSplitViewColumnWidth(min: 340, ideal: 460, max: 600)
            } detail: {
                splitDetail
            }
            .navigationSplitViewStyle(.balanced)
        } else {
            NavigationSplitView(columnVisibility: $columnVisibility) {
                sidebar
            } detail: {
                tabStack(for: router.selectedTab)
            }
            .navigationSplitViewStyle(.balanced)
        }
    }

    private var sidebar: some View {
        SideBar(selectedTab: router.selectedTab) { tab in
            router.select(tab)
        }
        .navigationSplitViewColumnWidth(SideBar.width)
        .toolbarVisibility(.hidden, for: .navigationBar)
    }

    private func tabStack(for tab: AppTab) -> some View {
        NavigationStack(path: router.path(for: tab)) {
            rootScreen(for: tab)
                .navigationDestination(for: Route.self, destination: destination)
        }
        .id(tab)
    }

    /// The split view's third column: the picked title, or a prompt to pick one.
    private var splitDetail: some View {
        NavigationStack(path: router.splitDetailPathBinding) {
            Group {
                if let id = router.splitDetailTitleID, appModel.title(with: id) != nil {
                    TitleDetailView(titleID: id, fromTonight: false, appModel: appModel)
                        .id(id)
                        // It's the column's first screen, so there's nothing to go back to.
                        .environment(\.hidesBackButton, true)
                } else {
                    ContentUnavailableView(
                        "Pick a title",
                        systemImage: "film",
                        description: Text("Choose a movie or show on your shelf to see its details here.")
                    )
                    .foregroundStyle(Theme.Colors.text)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.Colors.background.ignoresSafeArea())
                }
            }
            .navigationDestination(for: Route.self, destination: destination)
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
        case .smartList(let kind):
            SmartListView(kind: kind)
        case .list(let id):
            if let list = appModel.lists.first(where: { $0.id == id }) {
                ListDetailView(list: list)
            }
        case .reviews(let highlightedID):
            ReviewsView(highlightedTitleID: highlightedID, isPushed: true)
        case .addTitle(let prefill):
            AddTitleView(
                appModel: appModel,
                prefill: prefill.flatMap(appModel.movie(for:))
            )
        case .scanBarcode:
            ScanBarcodeView(appModel: appModel)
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
        case .browse(let mode):
            BrowseView(appModel: appModel, mode: mode)
        case .browseGenre(let name):
            BrowseGroupView(kind: .genre, name: name)
        case .browseActor(let name):
            BrowseGroupView(kind: .actor, name: name)
        case .tag(let id):
            TagDetailView(tagID: id)
        case .acknowledgments:
            AcknowledgmentsView()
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
