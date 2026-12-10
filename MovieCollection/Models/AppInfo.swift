//
//  AppInfo.swift
//  MovieCollection
//
//  Purpose: Facts about the app shown in Profile › About: version, feedback
//  and privacy links, and the credit TMDB's terms require.
//  Used in: ProfileView.
//

import Foundation

nonisolated enum AppInfo {
    /// True when UI tests launch the app (with "-UITesting"). Sample-data
    /// shortcuts that people don't see are shown only then.
    static var isUITesting: Bool { ProcessInfo.processInfo.arguments.contains("-UITesting") }

    /// The app's name as shown on the Home Screen and in the iPad sidebar.
    static let displayName = "Movie Library"

    /// Where docs/privacy.md is published. GitHub Pages serves the whole
    /// repository from main, so it's under /docs. Nil hides the link in About.
    static let privacyPolicyURL = URL(string: "https://barlee1.github.io/movie-collections/docs/privacy.html")

    /// Where "Send feedback" emails and Friends reports go. For now it's the
    /// developer's own address; swap in a dedicated one any time (it takes an
    /// app update to reach people who already have the app). TestFlight's
    /// own screenshot feedback works either way.
    static let feedbackEmail: String? = "kyleeb2255@gmail.com"

    /// A pre-addressed feedback email with the version filled in.
    static var feedbackURL: URL? {
        guard let feedbackEmail else { return nil }
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = feedbackEmail
        components.queryItems = [URLQueryItem(name: "subject", value: "Movie Library feedback (\(versionText))")]
        return components.url
    }

    /// The deployed revoke-apple-signin function (see /supabase), e.g.
    /// "https://<project>.supabase.co/functions/v1/revoke-apple-signin".
    /// Deleting a friends account revokes Sign in with Apple through it.
    /// Until it's set, deleting still removes everything from iCloud, and the
    /// person is told how to remove the app from their Apple Account.
    static let appleRevocationURL: URL? = nil

    /// The iCloud container the shelf syncs with (the same one Friends uses).
    /// Set to nil to keep the shelf only on the device, for example when
    /// building with another team that can't use this container.
    static let iCloudContainer: String? = "iCloud.brownk1.MovieCollection"

    /// TMDB's required attribution wording.
    static let tmdbCredit = "This product uses the TMDB API but is not endorsed or certified by TMDB."
    static let tmdbURL = URL(string: "https://www.themoviedb.org")
    /// Required wherever TMDB's where-to-buy data is shown.
    static let justWatchCredit = "Where-to-buy data from JustWatch."
    static let justWatchURL = URL(string: "https://www.justwatch.com")

    /// e.g. "Version 1.0 (3)"
    static var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "Version \(version) (\(build))"
    }
}
