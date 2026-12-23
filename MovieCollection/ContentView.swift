//
//  ContentView.swift
//  MovieCollection
//
//  Created by Kylee Brown on 9/24/26.
//

import SwiftUI

struct ContentView: View {
    @Environment(AppViewModel.self) private var appModel
    @Environment(SocialViewModel.self) private var social
    @State private var router = AppRouter()

    var body: some View {
        Group {
            switch appModel.loadState {
            case .loading:
                ProgressView("Loading your shelf…")
                    .tint(Theme.Colors.action)
                    .font(Theme.Fonts.body(15))
            case .failed(let message):
                VStack(spacing: 12) {
                    Text("Couldn't load your shelf")
                        .font(Theme.Fonts.heading(24))
                    Text(message)
                        .font(Theme.Fonts.body(15))
                        .foregroundStyle(Theme.Colors.textMuted)
                        .multilineTextAlignment(.center)
                }
                .padding(Theme.Spacing.page)
            case .ready:
                // No setup needed first: new users explore as a guest right away.
                RootTabView(appModel: appModel)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Theme.Colors.text)
        .background(Theme.Colors.background.ignoresSafeArea())
        .environment(router)
        // Shares shelf changes with friends, after a short pause so a burst of
        // edits (like an import) is sent once.
        .task(id: publishKey) {
            guard appModel.loadState == .ready, social.isReady else { return }
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            await social.publish(appModel.everyTitle)
        }
        // Titles matched to TMDB get their posters, including ones added before posters existed.
        .task(id: appModel.titles.count) {
            guard appModel.loadState == .ready else { return }
            await appModel.fillMissingPosters()
        }
        .task(id: appModel.profile?.name) {
            if let name = appModel.profile?.name, appModel.profile?.isGuest == false {
                await social.syncDisplayName(name)
            }
        }
        // Invite links like movielibrary://friend/kylee open that person on Friends.
        .onOpenURL { url in
            guard let handle = SocialHandle.handle(fromInvite: url) else { return }
            social.pendingInviteHandle = handle
            router.select(.profile)
            router.push(.friends)
        }
        .alert("Something went wrong", isPresented: errorIsShowing) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(appModel.errorMessage ?? "")
        }
    }

    /// Changes whenever the shelf, the friends account, or its sharing switches change.
    private var publishKey: String {
        "\(appModel.loadState == .ready)-\(appModel.shelfRevision)-\(social.account?.id ?? "")-\(social.account?.sharing.hashValue ?? 0)"
    }

    /// Shows the alert while there's a save error, and clears it on dismiss.
    private var errorIsShowing: Binding<Bool> {
        Binding(
            get: { appModel.errorMessage != nil },
            set: { if !$0 { appModel.errorMessage = nil } }
        )
    }
}

#Preview {
    let appModel = AppViewModel.preview()
    ContentView()
        .environment(appModel)
        .environment(SocialViewModel.preview())
        .task { await appModel.start() }
}
