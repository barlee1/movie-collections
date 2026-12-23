//
//  ProfileView.swift
//  MovieCollection
//
//  Purpose: The Profile tab: the user's photo and name, movie and TV show
//  counts, Your reviews, their streaming services, shortcuts to friends and
//  Add, and a gear that opens Settings (where the name and photo are edited).
//  Guests see the sign-in page here instead.
//  Used in: RootTabView (Profile tab).
//

import SwiftUI

struct ProfileView: View {
    @Environment(\.usesWideLayout) private var usesWideLayout
    @Environment(AppViewModel.self) private var appModel
    @Environment(AppRouter.self) private var router
    @State private var isEditingSubscriptions = false

    var body: some View {
        if appModel.isGuest {
            SignInView(appModel: appModel, reason: "Sign in to set up your profile: your name, photo, and the streaming services you pay for.")
        } else {
            signedInProfile
        }
    }

    @ViewBuilder
    private var signedInProfile: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack {
                    Spacer()
                    settingsButton
                }
                .padding(.bottom, -20)

                // iPad: you and your shelf on the left, services and actions on the right.
                if usesWideLayout {
                    HStack(alignment: .top, spacing: 36) {
                        VStack(alignment: .leading, spacing: 24) {
                            profileHeader
                            stats
                            reviewsRow
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        VStack(alignment: .leading, spacing: 24) {
                            servicesSection
                            actions
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                } else {
                    profileHeader
                    stats
                    reviewsRow
                    servicesSection
                    actions
                }
            }
            .padding(usesWideLayout ? 36 : 24)
            .readableWidth(usesWideLayout ? Theme.Layout.wideWidth : Theme.Layout.readableWidth)
        }
        .themedScreen()
        .sheet(isPresented: $isEditingSubscriptions) {
            EditSubscriptionsSheet(current: appModel.subscriptions) { services in
                appModel.setSubscriptions(services)
            }
        }
    }

    // MARK: - Signed-in pieces

    private var profileHeader: some View {
        let profile = appModel.profile ?? UserProfile(name: "")
        let reviewCount = appModel.reviewedTitles.count
        return HStack(spacing: 18) {
            ProfileAvatar(profile: profile)

            VStack(alignment: .leading, spacing: 4) {
                Text(profile.name)
                    .font(Theme.Fonts.heading(28, relativeTo: .title))
                    .accessibilityAddTraits(.isHeader)
                Text("\(reviewCount) \(reviewCount == 1 ? "review" : "reviews") written")
                    .font(Theme.Fonts.body(14, relativeTo: .subheadline))
                    .foregroundStyle(Theme.Colors.textMuted)
            }
        }
    }

    /// Opens every review the user has written.
    private var reviewsRow: some View {
        let count = appModel.reviewedTitles.count
        return Button {
            router.push(.reviews())
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "text.bubble")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.Colors.action)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                Text("Your reviews")
                    .font(Theme.Fonts.body(16, weight: .semibold))
                Spacer()
                Text("\(count)")
                    .font(Theme.Fonts.body(15, relativeTo: .subheadline))
                    .foregroundStyle(Theme.Colors.textMuted)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.Colors.textMuted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .cardStyle(bordered: true)
        .accessibilityLabel("Your reviews, \(count)")
    }

    /// Movie and TV counts, and how much of the shelf has been watched.
    private var stats: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 12) {
                statCard(count: appModel.movieCount, label: "Movies")
                statCard(count: appModel.tvShowCount, label: "TV Shows")
            }
            WatchProgressBar(watched: appModel.watchedCount, total: appModel.titles.count)
        }
    }

    private var servicesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Streaming Services")
                    .font(Theme.Fonts.heading(20, relativeTo: .title3))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Edit") { isEditingSubscriptions = true }
                    .buttonStyle(.pill(.secondary, fontSize: 15, height: 36, fullWidth: false))
                    .accessibilityLabel("Edit streaming services")
            }
            if appModel.subscriptions.isEmpty {
                Text("No services yet. Tap Edit to add the ones you pay for.")
                    .font(Theme.Fonts.body(14, relativeTo: .subheadline))
                    .foregroundStyle(Theme.Colors.textMuted)
            } else {
                FlowLayout {
                    ForEach(appModel.subscriptions) { service in
                        TagView(text: service.rawValue, style: .main, size: .large)
                    }
                }
            }
        }
        .animation(.snappy, value: appModel.subscriptions)
    }

    private var actions: some View {
        VStack(spacing: 12) {
            Button("See what your friends are watching") { router.push(.friends) }
                .buttonStyle(.pill(.alt))
            Button("Add to your Collection") { router.select(.add) }
                .buttonStyle(.pill(.primary))
        }
    }

    private var settingsButton: some View {
        Button {
            router.push(.settings)
        } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Theme.Colors.text)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.trailing, -12)
        .accessibilityLabel("Settings")
    }

    private func statCard(count: Int, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(count)")
                .font(Theme.Fonts.heading(32, relativeTo: .largeTitle))
                .foregroundStyle(Theme.Colors.statNumber)
                .contentTransition(.numericText())
            Text(label)
                .font(Theme.Fonts.body(14, relativeTo: .subheadline))
        }
        .cardStyle(background: Theme.Colors.tintSecondary)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    let appModel = AppViewModel.preview()
    NavigationStack {
        ProfileView()
    }
    .environment(appModel)
    .environment(AppRouter())
    .task { await appModel.start() }
}
