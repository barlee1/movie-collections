//
//  FriendsView.swift
//  MovieCollection
//
//  Purpose: Friends. Signing in with Apple and picking a @handle, then a
//  feed of what friends shared (reviews, watches, shelf titles), the
//  friends list, and requests. Find people by @handle or share an invite
//  link. Every person and item can be reported or blocked.
//  Used in: RootTabView (Route.friends), opened from Profile.
//

import AuthenticationServices
import SwiftUI

struct FriendsView: View {
    @Environment(SocialViewModel.self) private var social
    @Environment(AppViewModel.self) private var appModel

    private enum Section: String, CaseIterable, Identifiable {
        case feed = "Feed"
        case friends = "Friends"
        case requests = "Requests"
        var id: Self { self }
    }

    @State private var section: Section = .feed
    @State private var finding: FindRequest?
    @State private var confirming: Confirmation?

    /// The Find sheet, empty or opened from an invite link.
    private struct FindRequest: Identifiable {
        let id = UUID()
        var handle = ""
        var fromInvite = false
    }

    /// Removing or blocking someone asks first.
    private struct Confirmation: Identifiable {
        enum Action { case remove, block }
        let action: Action
        let person: SocialAccount
        var id: String { "\(action)-\(person.id)" }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                BackButton()
                ScreenHeader(title: "Friends", subtitle: social.account.map { "You're @\($0.handle)" }, titleSize: 34)

                if !social.isSignedIn {
                    SignInCard()
                } else if !social.hasLoaded {
                    loadingRow
                } else if social.needsHandle {
                    HandleSetupCard(suggestedName: appModel.profile?.name ?? "")
                } else if social.isReady {
                    actions
                    Picker("Show", selection: $section) {
                        ForEach(Section.allCases) { section in
                            Text(label(for: section)).tag(section)
                        }
                    }
                    .pickerStyle(.segmented)
                    switch section {
                    case .feed: feed
                    case .friends: friendsList
                    case .requests: requests
                    }
                } else {
                    // Signed in, but the account couldn't be loaded (often no iCloud).
                    Button("Try again") { Task { await social.load() } }
                        .buttonStyle(.pill(.secondary, fontSize: 15, height: 44))
                }
            }
            .padding(.horizontal, Theme.Spacing.page)
            .padding(.top, 16)
            .padding(.bottom, 32)
            .readableWidth()
        }
        .refreshable { await social.refresh() }
        .themedScreen()
        .task { await social.refresh() }
        // An invite link opens Find with that person filled in.
        .task(id: social.pendingInviteHandle) { openPendingInvite() }
        .onChange(of: social.isReady) { openPendingInvite() }
        .sheet(item: $finding) { request in
            FindPersonSheet(initialHandle: request.handle, fromInvite: request.fromInvite)
        }
        .confirmationDialog(
            confirming.map { $0.action == .block ? "Block @\($0.person.handle)?" : "Remove @\($0.person.handle)?" } ?? "",
            isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
            titleVisibility: .visible,
            presenting: confirming
        ) { confirmation in
            switch confirmation.action {
            case .remove:
                Button("Remove Friend", role: .destructive) { Task { await social.remove(confirmation.person) } }
            case .block:
                Button("Block", role: .destructive) { Task { await social.block(confirmation.person) } }
            }
        } message: { confirmation in
            switch confirmation.action {
            case .remove:
                Text("You'll stop seeing each other's reviews, watches, and shelf. You can send a new request later.")
            case .block:
                Text("They won't be able to find you or send requests, and you won't see anything they share. They aren't told.")
            }
        }
        .alert(
            "Friends",
            isPresented: Binding(get: { social.errorMessage != nil }, set: { if !$0 { social.errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(social.errorMessage ?? "")
        }
    }

    private func label(for section: Section) -> String {
        let count = social.circle.incomingRequests.count
        return section == .requests && count > 0 ? "Requests (\(count))" : section.rawValue
    }

    private func openPendingInvite() {
        guard social.isReady, let handle = social.pendingInviteHandle else { return }
        social.pendingInviteHandle = nil
        finding = FindRequest(handle: handle, fromInvite: true)
    }

    private var loadingRow: some View {
        HStack(spacing: 10) {
            ProgressView()
            Text("Loading your friends…")
        }
        .font(Theme.Fonts.body(15))
        .foregroundStyle(Theme.Colors.textMuted)
        .frame(maxWidth: .infinity, minHeight: 80)
    }

    // MARK: - Actions

    private var actions: some View {
        HStack(spacing: 10) {
            Button {
                finding = FindRequest()
            } label: {
                Label("Find people", systemImage: "magnifyingglass")
            }
            .buttonStyle(.pill(.primary, typeface: .body, fontSize: 15, height: 44))

            if let handle = social.account?.handle, let url = SocialHandle.inviteURL(for: handle) {
                ShareLink(
                    item: url,
                    subject: Text("Be my friend on Movie Library"),
                    message: Text("Add me on Movie Library: @\(handle)")
                ) {
                    Label("Invite", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.pill(.secondary, typeface: .body, fontSize: 15, height: 44))
            }
        }
    }

    // MARK: - Feed

    @ViewBuilder
    private var feed: some View {
        if social.feed.isEmpty {
            emptyNote(
                social.circle.friends.isEmpty
                    ? "Add friends to see what they're watching. Tap Find people or send your invite link."
                    : "Nothing shared yet. Reviews, watches, and new titles from your friends show up here."
            )
        } else {
            ForEach(social.feed) { item in
                if let person = social.person(item.ownerID) {
                    FeedItemCard(item: item, person: person, reportURL: social.reportURL(for: person, item: item)) {
                        confirming = Confirmation(action: .block, person: person)
                    }
                }
            }
        }
    }

    // MARK: - Friends

    @ViewBuilder
    private var friendsList: some View {
        if social.circle.friends.isEmpty {
            emptyNote("No friends yet. Friends see each other's reviews, watches, and shelf, depending on what each of you shares.")
        } else {
            ForEach(social.circle.friends) { person in
                PersonRow(person: person) {
                    Menu {
                        Button("Remove Friend", systemImage: "person.badge.minus") {
                            confirming = Confirmation(action: .remove, person: person)
                        }
                        moderationButtons(for: person)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 22))
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Options for \(person.displayName)")
                }
            }
        }
    }

    // MARK: - Requests

    @ViewBuilder
    private var requests: some View {
        if social.circle.incomingRequests.isEmpty && social.circle.outgoingRequests.isEmpty {
            emptyNote("No requests right now.")
        }
        if !social.circle.incomingRequests.isEmpty {
            SectionLabel(text: "Asking to be your friend", size: 12)
            ForEach(social.circle.incomingRequests) { person in
                PersonRow(person: person) {
                    HStack(spacing: 6) {
                        Button("Accept") { Task { await social.accept(person) } }
                            .buttonStyle(.pill(.primary, typeface: .body, fontSize: 14, height: 36, fullWidth: false))
                        Menu {
                            Button("Decline", systemImage: "xmark") { Task { await social.decline(person) } }
                            moderationButtons(for: person)
                        } label: {
                            Image(systemName: "ellipsis.circle")
                                .font(.system(size: 22))
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("More options for \(person.displayName)")
                    }
                }
            }
        }
        if !social.circle.outgoingRequests.isEmpty {
            SectionLabel(text: "Waiting for them", size: 12)
                .padding(.top, 8)
            ForEach(social.circle.outgoingRequests) { person in
                PersonRow(person: person) {
                    Button("Cancel") { Task { await social.remove(person) } }
                        .buttonStyle(.pill(.secondary, typeface: .body, fontSize: 14, height: 36, fullWidth: false))
                        .accessibilityLabel("Cancel request to \(person.displayName)")
                }
            }
        }
    }

    /// Report (when a feedback email is set) and Block, for any person.
    @ViewBuilder
    private func moderationButtons(for person: SocialAccount) -> some View {
        if let url = social.reportURL(for: person) {
            Link(destination: url) { Label("Report", systemImage: "exclamationmark.bubble") }
        }
        Button("Block", systemImage: "hand.raised", role: .destructive) {
            confirming = Confirmation(action: .block, person: person)
        }
    }

    private func emptyNote(_ text: String) -> some View {
        Text(text)
            .font(Theme.Fonts.body(15, relativeTo: .subheadline))
            .foregroundStyle(Theme.Colors.textMuted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardStyle(background: Theme.Colors.tintNeutral)
    }
}

// MARK: - Signing in

/// What Friends does, with the Sign in with Apple button.
private struct SignInCard: View {
    @Environment(SocialViewModel.self) private var social
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label {
                Text("See what your friends are watching")
                    .font(Theme.Fonts.heading(20, relativeTo: .title3))
            } icon: {
                Image(systemName: "person.2.fill")
                    .foregroundStyle(Theme.Colors.action)
            }
            VStack(alignment: .leading, spacing: 6) {
                bullet("Friends are two-way: you send a request, and they accept.")
                bullet("Share your reviews, your shelf, and what you've watched. Each has its own switch in Settings.")
                bullet("Your account starts as Friends only, so only friends see what you share.")
                bullet("Family members, their photos, and their ratings are never shared.")
            }
            .font(Theme.Fonts.body(14, relativeTo: .subheadline))

            SignInWithAppleButton(.signIn) { request in
                social.configure(request)
            } onCompletion: { result in
                Task { await social.completeAppleSignIn(result) }
            }
            .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
            .frame(height: 50)
            .clipShape(.capsule)

            Text("Your friends account is kept in iCloud, so you need to be signed in to iCloud too.")
                .font(Theme.Fonts.body(12, relativeTo: .caption))
                .foregroundStyle(Theme.Colors.textMuted)
        }
        .cardStyle(bordered: true)
    }

    private func bullet(_ text: String) -> some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: "checkmark")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.Colors.action)
        }
    }
}

/// Picking a @handle after signing in.
private struct HandleSetupCard: View {
    @Environment(SocialViewModel.self) private var social
    let suggestedName: String
    @State private var handle = ""
    @State private var isSaving = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Pick your handle")
                .font(Theme.Fonts.heading(20, relativeTo: .title3))
            Text("Friends find you by your handle, like @\(suggestion). You can't change it later.")
                .font(Theme.Fonts.body(14, relativeTo: .subheadline))
                .foregroundStyle(Theme.Colors.textMuted)
            HStack(spacing: 4) {
                Text("@")
                    .font(Theme.Fonts.body(17, weight: .bold))
                TextField("handle", text: $handle)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textContentType(.username)
                    .submitLabel(.done)
                    .onSubmit(save)
                    .accessibilityLabel("Handle")
            }
            .pillField()
            if !handle.isEmpty, let problem = SocialHandle.problem(with: SocialHandle.normalized(handle)) {
                Text(problem)
                    .font(Theme.Fonts.body(13, relativeTo: .footnote))
                    .foregroundStyle(Theme.Colors.error)
            }
            Button(action: save) {
                if isSaving { ProgressView().tint(Theme.Colors.onAction) } else { Text("Create my account") }
            }
            .buttonStyle(.pill(.primary, fontSize: 16, height: 50))
            .disabled(isSaving || SocialHandle.problem(with: SocialHandle.normalized(handle)) != nil)

            Button("Not now") { social.signOut() }
                .font(Theme.Fonts.body(14, weight: .semibold))
                .foregroundStyle(Theme.Colors.link)
        }
        .cardStyle(bordered: true)
        .onAppear { if handle.isEmpty { handle = suggestion } }
    }

    /// The profile name squeezed into a handle, e.g. "Ella Lauren" → "ellalauren".
    private var suggestion: String {
        let cleaned = suggestedName.lowercased().filter { $0.isLetter && $0.isASCII || $0.isNumber }
        return String(cleaned.prefix(SocialHandle.lengthRange.upperBound))
    }

    private func save() {
        guard !isSaving else { return }
        isSaving = true
        Task {
            _ = await social.createAccount(handle: handle, displayName: suggestedName)
            isSaving = false
        }
    }
}

// MARK: - Finding people

/// Look up someone by @handle and send a request.
private struct FindPersonSheet: View {
    @Environment(SocialViewModel.self) private var social
    @Environment(\.dismiss) private var dismiss
    let fromInvite: Bool
    @State private var handle: String
    @State private var result: SocialViewModel.SearchResult?
    @State private var isSearching = false

    init(initialHandle: String, fromInvite: Bool) {
        self.fromInvite = fromInvite
        _handle = State(initialValue: initialHandle)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 4) {
                        Text("@")
                            .font(Theme.Fonts.body(17, weight: .bold))
                        TextField("handle", text: $handle)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.search)
                            .onSubmit(search)
                            .accessibilityLabel("Handle to find")
                    }
                    .pillField()
                    Button("Search", action: search)
                        .buttonStyle(.pill(.primary, typeface: .body, fontSize: 15, height: 44))
                        .disabled(handle.trimmed.isEmpty || isSearching)

                    if isSearching {
                        ProgressView().frame(maxWidth: .infinity)
                    } else if let result {
                        resultView(result)
                    }

                    Text("Only Public accounts show up in search. Friends-only people can send you their invite link instead.")
                        .font(Theme.Fonts.body(13, relativeTo: .footnote))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
                .padding(Theme.Spacing.page)
            }
            .foregroundStyle(Theme.Colors.text)
            .background(Theme.Colors.background.ignoresSafeArea())
            .navigationTitle(fromInvite ? "Invite" : "Find people")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .tint(Theme.Colors.action)
        .presentationDetents([.medium, .large])
        .task { if fromInvite { search() } }
    }

    @ViewBuilder
    private func resultView(_ result: SocialViewModel.SearchResult) -> some View {
        switch result {
        case .notFound:
            Text("No one with that handle, or their account is Friends only.")
                .font(Theme.Fonts.body(15))
                .foregroundStyle(Theme.Colors.textMuted)
        case .yourself:
            Text("That's you!")
                .font(Theme.Fonts.body(15))
        case .found(let person):
            PersonRow(person: person) {
                if social.isFriend(person.id) {
                    Text("Friends")
                        .font(Theme.Fonts.body(14, weight: .bold))
                        .foregroundStyle(Theme.Colors.textMuted)
                } else if social.hasRequested(person.id) {
                    Text("Requested")
                        .font(Theme.Fonts.body(14, weight: .bold))
                        .foregroundStyle(Theme.Colors.textMuted)
                } else {
                    Button(social.hasRequestFrom(person.id) ? "Accept" : "Add friend") {
                        Task { await social.sendRequest(to: person) }
                    }
                    .buttonStyle(.pill(.primary, typeface: .body, fontSize: 14, height: 36, fullWidth: false))
                }
            }
        }
    }

    private func search() {
        guard !handle.trimmed.isEmpty else { return }
        isSearching = true
        Task {
            result = await social.find(handle: handle, fromInvite: fromInvite)
            isSearching = false
        }
    }
}

// MARK: - Rows and cards

/// A person's initials, name, and @handle, with controls on the right.
private struct PersonRow<Trailing: View>: View {
    let person: SocialAccount
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            PersonInitials(person: person, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(person.displayName)
                    .font(Theme.Fonts.body(16, weight: .semibold))
                Text("@\(person.handle)")
                    .font(Theme.Fonts.body(13, relativeTo: .footnote))
                    .foregroundStyle(Theme.Colors.textMuted)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            trailing
        }
        .cardStyle(padding: 12, bordered: true)
    }
}

private struct PersonInitials: View {
    let person: SocialAccount
    var size: CGFloat = 24

    var body: some View {
        Text(person.initials)
            .font(Theme.Fonts.body(size * 0.4, weight: .bold, relativeTo: .caption2))
            .foregroundStyle(Theme.Colors.onHighlight)
            .frame(width: size, height: size)
            .background(Theme.Colors.highlight, in: Circle())
            .accessibilityHidden(true)
    }
}

/// One shared item. Reviews get the design's dark card; watches and new
/// shelf titles are lighter one-liners.
private struct FeedItemCard: View {
    let item: FeedItem
    let person: SocialAccount
    let reportURL: URL?
    let onBlock: () -> Void

    var body: some View {
        if item.kind == .review {
            VStack(alignment: .leading, spacing: 10) {
                header
                HStack(alignment: .top, spacing: 12) {
                    poster(width: 56, height: 84)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(item.titleWithYear)
                            .font(Theme.Fonts.heading(19, relativeTo: .headline))
                        if let rating = item.rating {
                            StarRatingView(rating: rating, onColor: Theme.Colors.starOnDark, offColor: Theme.Colors.starOffOnDark)
                        }
                    }
                }
                if let text = item.text {
                    Text(text)
                        .font(Theme.Fonts.body(14, relativeTo: .subheadline))
                        .foregroundStyle(Theme.Colors.onDarkCardMuted)
                        .lineSpacing(3)
                }
            }
            .foregroundStyle(Theme.Colors.onDarkCard)
            .cardStyle(background: Theme.Colors.darkCard)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                header
                HStack(alignment: .top, spacing: 10) {
                    poster(width: 36, height: 54)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(summary)
                            .font(Theme.Fonts.body(15, relativeTo: .subheadline))
                        if let note = item.text {
                            Text(note)
                                .font(Theme.Fonts.body(13, relativeTo: .footnote))
                                .foregroundStyle(Theme.Colors.textMuted)
                        }
                    }
                }
            }
            .cardStyle(bordered: true)
        }
    }

    /// The movie's TMDB poster, or its letter tile.
    private func poster(width: CGFloat, height: CGFloat) -> some View {
        PosterArt(
            title: item.title, letter: TitleDisplay.posterLetter(for: item.title),
            source: PosterImage.url(path: item.posterPath, width: .grid).map(PosterSource.url) ?? .none
        )
        .frame(width: width, height: height)
        .clipShape(.rect(cornerRadius: Theme.Radius.sm))
    }

    /// e.g. "Watched Paddington 2 (2017)" or "Added Arrival (2016) on DVD"
    private var summary: String {
        switch item.kind {
        case .watch: "Watched \(item.titleWithYear)"
        case .shelf: "Added \(item.titleWithYear)" + (item.format.map { " · \($0.rawValue)" } ?? "")
        case .review: item.titleWithYear
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            PersonInitials(person: person)
            Text(person.displayName)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(item.date.displayText)
                .opacity(0.85)
            Menu {
                if let reportURL {
                    Link(destination: reportURL) { Label("Report", systemImage: "exclamationmark.bubble") }
                }
                Button("Block \(person.displayName)", systemImage: "hand.raised", role: .destructive, action: onBlock)
            } label: {
                Image(systemName: "ellipsis")
                    .frame(width: 32, height: 32)
                    .contentShape(.rect)
            }
            .accessibilityLabel("Report or block")
        }
        .font(Theme.Fonts.body(12, relativeTo: .caption))
    }
}

#Preview("Signed in") {
    let appModel = AppViewModel.preview()
    let social = SocialViewModel.preview(signedIn: true)
    NavigationStack {
        FriendsView()
    }
    .environment(appModel)
    .environment(social)
    .task {
        await appModel.start()
        await social.load()
    }
}

#Preview("Signed out") {
    NavigationStack {
        FriendsView()
    }
    .environment(AppViewModel.preview())
    .environment(SocialViewModel.preview())
}
