//
//  SettingsView.swift
//  MovieCollection
//
//  Purpose: Settings, opened from the gear on Profile: account (name and
//  photo, plus the friends account: Public or Friends only, what's shared,
//  and deleting it), streaming services, suggestions ("Own it instead"), family, organizing (locations and
//  tags), data (import, CSV export, sample movies, delete everything), and About (feedback,
//  privacy, TMDB and JustWatch credits, version).
//  Used in: RootTabView (Route.settings).
//

import CloudKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppViewModel.self) private var appModel
    @Environment(SocialViewModel.self) private var social
    @Environment(AppRouter.self) private var router
    @State private var isConfirmingAccountDeletion = false
    @State private var isEditingProfile = false
    @State private var isEditingSubscriptions = false
    @State private var isConfirmingSampleRemoval = false
    @State private var isConfirmingDeleteAll = false
    @State private var exportURL: URL?
    @State private var message: String?
    @Environment(\.usesWideLayout) private var usesWideLayout

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                BackButton()
                ScreenHeader(title: "Settings", titleSize: 34)

                // iPad: you and your services on the left, organizing and data on the right.
                if usesWideLayout {
                    HStack(alignment: .top, spacing: 32) {
                        VStack(alignment: .leading, spacing: 26) {
                            accountSection
                            servicesSection
                            suggestionsSection
                            familySection
                        }
                        VStack(alignment: .leading, spacing: 26) {
                            organizingSection
                            dataSection
                            aboutSection
                        }
                    }
                } else {
                    accountSection
                    servicesSection
                    suggestionsSection
                    familySection
                    organizingSection
                    dataSection
                    aboutSection
                }
            }
            .padding(.horizontal, usesWideLayout ? 36 : Theme.Spacing.page)
            .padding(.top, 16)
            .padding(.bottom, 32)
            .readableWidth(usesWideLayout ? Theme.Layout.wideWidth : Theme.Layout.readableWidth)
        }
        .themedScreen()
        // A fresh export file whenever the shelf changes, ready to share.
        .task(id: appModel.titles.count) { refreshExport() }
        .sheet(isPresented: $isEditingProfile) {
            if let profile = appModel.profile {
                EditProfileSheet(profile: profile) { appModel.updateProfile($0) }
            }
        }
        .sheet(isPresented: $isEditingSubscriptions) {
            EditSubscriptionsSheet(current: appModel.subscriptions) { appModel.setSubscriptions($0) }
        }
        .confirmationDialog("Remove the sample movies?", isPresented: $isConfirmingSampleRemoval, titleVisibility: .visible) {
            Button("Remove Sample Movies", role: .destructive) {
                let removed = appModel.removeSampleShelf()
                message = "Removed \(removed) sample \(removed == 1 ? "title" : "titles")."
            }
        } message: {
            Text("Any reviews or dates you added to them go too. Titles you added yourself stay.")
        }
        .confirmationDialog("Delete all your data?", isPresented: $isConfirmingDeleteAll, titleVisibility: .visible) {
            Button("Delete Everything", role: .destructive) {
                if appModel.deleteAllData() {
                    // The friends account stays in iCloud; this phone just leaves it.
                    social.signOut()
                    // The signed-out Profile shows sign-in, so leave Settings.
                    router.select(.shelf)
                }
            }
        } message: {
            Text("This removes every title, review, family member, and your profile from this phone, and from iCloud and your other devices if iCloud sync is on. It can't be undone. Export your shelf first to keep a copy. Your friends account isn't deleted; delete it under Account › Friends.")
        }
        .confirmationDialog("Delete your friends account?", isPresented: $isConfirmingAccountDeletion, titleVisibility: .visible) {
            Button("Delete Friends Account", role: .destructive) {
                Task {
                    switch await social.deleteAccount() {
                    case .deleted:
                        message = "Your friends account, handle, friendships, and everything you shared were deleted, and Sign in with Apple was turned off for Movie Library."
                    case .deletedButAppleAccessRemains:
                        message = "Your friends account, handle, friendships, and everything you shared were deleted. To also turn off Sign in with Apple, open the Settings app › your name › Sign in with Apple › Movie Library › Stop Using Apple Account."
                    case nil:
                        break
                    }
                }
            }
        } message: {
            Text("This deletes your @handle, your friendships, and everything you've shared from iCloud, and turns off Sign in with Apple for Movie Library. You'll confirm with Apple first. Your shelf on this phone stays. It can't be undone.")
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }

    // MARK: - Sections

    private var accountSection: some View {
        section("Account") {
            HStack(spacing: 14) {
                if let profile = appModel.profile {
                    ProfileAvatar(profile: profile, size: 52)
                    Text(profile.name)
                        .font(Theme.Fonts.body(17, weight: .semibold))
                }
                Spacer()
                Button("Edit") { isEditingProfile = true }
                    .buttonStyle(.pill(.secondary, fontSize: 15, height: 36, fullWidth: false))
                    .accessibilityLabel("Edit profile")
            }
            friendsAccount
        }
    }

    /// The friends account: who can find you, what you share, and leaving or deleting it.
    @ViewBuilder
    private var friendsAccount: some View {
        Divider().padding(.vertical, 8)
        SectionLabel(text: "Friends", size: 12)
        if let account = social.account {
            Text("You're @\(account.handle)")
                .font(Theme.Fonts.body(15, weight: .semibold))
            Picker("Who can find you", selection: Binding(
                get: { account.isPublic },
                set: { isPublic in Task { await social.setPublic(isPublic) } }
            )) {
                Text("Friends only").tag(false)
                Text("Public").tag(true)
            }
            .pickerStyle(.segmented)
            .padding(.vertical, 4)
            Text(account.isPublic
                ? "Anyone can find you by @handle and send a request. Only friends see what you share."
                : "You don't show up in search. People add you with your invite link, and only friends see what you share.")
                .font(Theme.Fonts.body(13, relativeTo: .footnote))
                .foregroundStyle(Theme.Colors.textMuted)
            sharingToggle("Reviews and ratings", systemImage: "star", isOn: \.reviews, account: account)
            sharingToggle("Your shelf", systemImage: "film.stack", isOn: \.shelf, account: account)
            sharingToggle("Watch activity", systemImage: "eye", isOn: \.watchActivity, account: account)
            Text("Family members, who you watched with, and their ratings are never shared.")
                .font(Theme.Fonts.body(13, relativeTo: .footnote))
                .foregroundStyle(Theme.Colors.textMuted)
            row("Sign out of Friends", systemImage: "rectangle.portrait.and.arrow.right") { social.signOut() }
            Button(role: .destructive) {
                isConfirmingAccountDeletion = true
            } label: {
                rowLabel("Delete friends account", systemImage: "person.crop.circle.badge.xmark", color: Theme.Colors.error)
            }
            .buttonStyle(.plain)
        } else {
            row("Set up Friends", detail: "Sign in with Apple", systemImage: "person.2") { router.push(.friends) }
        }
    }

    private func sharingToggle(
        _ title: String, systemImage: String, isOn keyPath: WritableKeyPath<SocialSharing, Bool>, account: SocialAccount
    ) -> some View {
        Toggle(isOn: Binding(
            get: { account.sharing[keyPath: keyPath] },
            set: { newValue in
                var sharing = account.sharing
                sharing[keyPath: keyPath] = newValue
                Task { await social.setSharing(sharing) }
            }
        )) {
            Label {
                Text("Share \(title.lowercased())")
            } icon: {
                Image(systemName: systemImage).frame(width: 24)
            }
            .font(Theme.Fonts.body(16, weight: .semibold))
        }
        .tint(Theme.Colors.action)
        .frame(minHeight: 44)
    }

    private var servicesSection: some View {
        section("Streaming services") {
            HStack(alignment: .firstTextBaseline) {
                Text(appModel.subscriptions.isEmpty ? "None yet" : appModel.subscriptions.map(\.rawValue).joined(separator: ", "))
                    .font(Theme.Fonts.body(15))
                    .foregroundStyle(appModel.subscriptions.isEmpty ? Theme.Colors.textMuted : Theme.Colors.text)
                Spacer()
                Button("Edit") { isEditingSubscriptions = true }
                    .buttonStyle(.pill(.secondary, fontSize: 15, height: 36, fullWidth: false))
                    .accessibilityLabel("Edit streaming services")
            }
        }
    }

    private var suggestionsSection: some View {
        @Bindable var appModel = appModel
        return section("Suggestions") {
            Toggle(isOn: $appModel.showsOwnItSuggestions) {
                Label {
                    Text("Own it instead")
                } icon: {
                    Image(systemName: "bag")
                        .frame(width: 24)
                }
                .font(Theme.Fonts.body(16, weight: .semibold))
            }
            .tint(Theme.Colors.action)
            .frame(minHeight: 44)
            Text("On movies you stream, show eBay and digital store links, so you can keep them even if you cancel the service.")
                .font(Theme.Fonts.body(13, relativeTo: .footnote))
                .foregroundStyle(Theme.Colors.textMuted)
        }
    }

    private var familySection: some View {
        section("Family") {
            row(
                "Family members",
                detail: appModel.hasFamily ? appModel.familyMembers.map(\.name).joined(separator: ", ") : "None yet",
                systemImage: "person.2"
            ) { router.push(.manageFamily) }
            Text("Who has seen what, their own ratings, and Tonight's \"Who's watching?\". Kept in your iCloud, never shared.")
                .font(Theme.Fonts.body(13, relativeTo: .footnote))
                .foregroundStyle(Theme.Colors.textMuted)
                .padding(.top, 4)
        }
    }

    private var organizingSection: some View {
        section("Organizing") {
            row("Locations", detail: "\(appModel.locations.count)", systemImage: "mappin.and.ellipse") { router.push(.manageLocations) }
            row("Tags", detail: appModel.tags.isEmpty ? "None yet" : "\(appModel.tags.count)", systemImage: "tag") { router.push(.manageTags) }
            row(
                "Custom fields",
                detail: appModel.customFields.isEmpty ? "None yet" : "\(appModel.customFields.count)",
                systemImage: "list.bullet.rectangle.portrait"
            ) { router.push(.manageCustomFields) }
            if !appModel.loanedOutTitles.isEmpty {
                Text("Loaned out: " + appModel.loanedOutTitles.flatMap { title in
                    title.loanedCopies.map { copy in
                        let name = title.hasSeveralCopies ? "\(title.title) on \(copy.formatName)" : title.title
                        let details = [copy.loanedTo, copy.loanDueOn.map { "due \($0.displayText)" }].compactMap { $0 }
                        return details.isEmpty ? name : "\(name) (\(details.joined(separator: ", ")))"
                    }
                }.joined(separator: ", "))
                .font(Theme.Fonts.body(13, relativeTo: .footnote))
                .foregroundStyle(Theme.Colors.textMuted)
                .padding(.top, 4)
            }
        }
    }

    private var dataSection: some View {
        section("Data") {
            ICloudSyncRow()
            row("Import a spreadsheet", systemImage: "tablecells") { router.push(.importSpreadsheet) }
            row("Import from Letterboxd", systemImage: "star") { router.push(.importLetterboxd) }

            if let exportURL, !appModel.titles.isEmpty {
                ShareLink(item: exportURL) {
                    rowLabel("Export shelf as CSV", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.plain)
            }

            if appModel.hasSampleTitles {
                row("Remove the sample movies", systemImage: "minus.circle") { isConfirmingSampleRemoval = true }
            }
            if !appModel.isSampleShelfLoaded {
                row("Load the sample movies", systemImage: "film.stack") {
                    let added = appModel.loadSampleShelf()
                    message = "Added \(added) sample \(added == 1 ? "title" : "titles") to your shelf."
                }
            }

            Button(role: .destructive) {
                isConfirmingDeleteAll = true
            } label: {
                rowLabel("Delete all data", systemImage: "trash", color: Theme.Colors.error)
            }
            .buttonStyle(.plain)
        }
    }

    private var aboutSection: some View {
        section("About") {
            if let feedbackURL = AppInfo.feedbackURL {
                Link(destination: feedbackURL) { rowLabel("Send feedback", systemImage: "envelope") }
                    .buttonStyle(.plain)
            }
            if let privacyURL = AppInfo.privacyPolicyURL {
                Link(destination: privacyURL) { rowLabel("Privacy policy", systemImage: "hand.raised") }
                    .buttonStyle(.plain)
            }
            row("Acknowledgments", systemImage: "heart.text.square") { router.push(.acknowledgments) }
            VStack(alignment: .leading, spacing: 6) {
                Text(AppInfo.tmdbCredit)
                if let tmdbURL = AppInfo.tmdbURL {
                    Link("themoviedb.org", destination: tmdbURL)
                        .tint(Theme.Colors.link)
                }
                Text(AppInfo.justWatchCredit)
                if let justWatchURL = AppInfo.justWatchURL {
                    Link("justwatch.com", destination: justWatchURL)
                        .tint(Theme.Colors.link)
                }
                Text(AppInfo.versionText)
            }
            .font(Theme.Fonts.body(13, relativeTo: .footnote))
            .foregroundStyle(Theme.Colors.textMuted)
            .padding(.top, 4)
        }
    }

    // MARK: - Builders

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(Theme.Fonts.heading(20, relativeTo: .title3))
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 4) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardStyle(bordered: true)
        }
    }

    private func row(_ title: String, detail: String? = nil, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            rowLabel(title, detail: detail, systemImage: systemImage)
        }
        .buttonStyle(.plain)
    }

    private func rowLabel(_ title: String, detail: String? = nil, systemImage: String, color: Color = Theme.Colors.text) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(title)
            Spacer()
            if let detail {
                Text(detail)
                    .font(Theme.Fonts.body(14, relativeTo: .subheadline))
                    .foregroundStyle(Theme.Colors.textMuted)
                    .lineLimit(1)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.Colors.textMuted)
                    .accessibilityHidden(true)
            }
        }
        .font(Theme.Fonts.body(16, weight: .semibold))
        .foregroundStyle(color)
        .frame(minHeight: 44)
        .contentShape(.rect)
    }

    private func refreshExport() {
        exportURL = try? CollectionExporter.exportFile(for: appModel.titles, customFields: appModel.customFields)
    }
}

#Preview {
    let appModel = AppViewModel.preview()
    NavigationStack {
        SettingsView()
    }
    .environment(appModel)
    .environment(SocialViewModel.preview(signedIn: true))
    .environment(AppRouter())
    .task { await appModel.start() }
}

/// Settings › Data: whether the shelf is syncing with the user's iCloud.
private struct ICloudSyncRow: View {
    @Environment(AppViewModel.self) private var appModel
    @State private var accountStatus: CKAccountStatus?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: isOn ? "icloud" : "icloud.slash")
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("iCloud sync")
                    .font(Theme.Fonts.body(16, weight: .semibold))
                Text(detail)
                    .font(Theme.Fonts.body(14, relativeTo: .subheadline))
                    .foregroundStyle(Theme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.Colors.text)
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
        .task {
            // Only asked when syncing is set up: making a container without the
            // iCloud capability would stop the app.
            guard appModel.syncsWithICloud, let id = AppInfo.iCloudContainer else { return }
            accountStatus = try? await CKContainer(identifier: id).accountStatus()
        }
    }

    private var isOn: Bool { appModel.syncsWithICloud && accountStatus == .available }

    private var detail: String {
        guard appModel.syncsWithICloud else { return "Off in this build. Your shelf is saved on this device only." }
        switch accountStatus {
        case .available:
            if let last = appModel.lastICloudSync {
                return "On. Updated from your other devices \(last.formatted(.relative(presentation: .named)))."
            }
            return "On. Your shelf is saved in your iCloud account and shows up on your iPhone and iPad."
        case .noAccount:
            return "Sign in to iCloud in the Settings app to keep your shelf in iCloud. Until then it's saved on this device."
        case .restricted, .temporarilyUnavailable:
            return "iCloud isn't available right now. Your changes are saved here and sync later."
        default:
            return "Checking iCloud…"
        }
    }
}
