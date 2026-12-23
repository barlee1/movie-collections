//
//  MovieCollectionApp.swift
//  MovieCollection
//
//  Created by Kylee Brown on 9/24/26.
//

import SwiftData
import SwiftUI

@main
struct MovieCollectionApp: App {
    private let container: ModelContainer
    @State private var appModel: AppViewModel
    @State private var social: SocialViewModel

    init() {
        let arguments = ProcessInfo.processInfo.arguments
        // UI tests launch with "-UITesting" to get a fresh, throwaway shelf every run,
        // so they never change the real saved data. On its own that starts as a
        // brand-new guest; adding "-SampleShelf" starts as the set-up sample
        // user (Ella) with the 30 sample titles instead.
        let isUITesting = arguments.contains("-UITesting")
        let startsWithSampleShelf = isUITesting && arguments.contains("-SampleShelf")

        // The shelf syncs with the user's private iCloud database (UI tests stay
        // in memory). The app can't work without a store, so failing here is fatal.
        let container: ModelContainer
        let syncsWithICloud: Bool
        do {
            if isUITesting {
                (container, syncsWithICloud) = (try CollectionStore.makeContainer(inMemory: true), false)
            } else {
                (container, syncsWithICloud) = try CollectionStore.makeAppContainer(iCloudContainer: AppInfo.iCloudContainer)
            }
        } catch {
            fatalError("Could not create the collection store: \(error)")
        }
        self.container = container

        let settings =
            isUITesting
            ? UserDefaults(suiteName: "MovieCollectionUITesting-\(UUID().uuidString)") ?? .standard
            : .standard
        let appModel = AppViewModel(
            store: CollectionStore(container: container, syncsWithICloud: syncsWithICloud),
            // UI tests stay offline so their search results never change.
            remoteCatalog: isUITesting ? nil : TMDBClient.fromBundle(),
            settings: settings,
            // UI tests never schedule real notifications.
            loanReminders: isUITesting ? NoLoanReminders() : SystemLoanReminders(),
            // UI tests stay offline and only know the sample barcode.
            barcodeLookup: isUITesting ? FakeBarcodeLookup.sample : UPCItemDBClient()
        )
        if startsWithSampleShelf {
            appModel.setProfile(.sample)
            appModel.loadsSampleShelfOnStart = true
        }
        _appModel = State(initialValue: appModel)
        // UI tests use in-memory friends, so they never touch iCloud.
        _social = State(
            initialValue: isUITesting
                ? SocialViewModel(service: InMemorySocialService(), settings: settings, checksAppleCredential: false)
                : SocialViewModel(
                    service: CloudKitSocialService(),
                    settings: settings,
                    appleRevoker: AppInfo.appleRevocationURL.map { AppleSignInRevoker(endpoint: $0) }
                )
        )
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(appModel)
                .environment(social)
                .task { await appModel.start() }
                .task { await social.start() }
        }
        .modelContainer(container)
    }
}
