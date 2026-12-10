//
//  AcknowledgmentsView.swift
//  MovieCollection
//
//  Purpose: Settings › About › Acknowledgments: the data, services, fonts,
//  and artwork the app uses from other people, with links and licenses.
//  The same list is in the README's Credits section.
//  Used in: RootTabView (Route.acknowledgments), opened from Settings.
//

import SwiftUI

struct AcknowledgmentsView: View {
    /// One credit: what it is, who it's from, and where to read more.
    private struct Credit: Identifiable {
        let name: String
        let detail: String
        var url: URL?
        var id: String { name }
    }

    private let credits: [Credit] = [
        Credit(
            name: "The Movie Database (TMDB)",
            detail: "Movie details, posters, and search. \(AppInfo.tmdbCredit) The bundled 200-movie catalog was also built from TMDB data.",
            url: URL(string: "https://www.themoviedb.org")),
        Credit(
            name: "JustWatch",
            detail: "Where-to-buy links for \"Own it instead\", through TMDB.",
            url: URL(string: "https://www.justwatch.com")),
        Credit(
            name: "UPCitemdb",
            detail: "Looks up the product name for a scanned barcode. Only the barcode number is sent.",
            url: URL(string: "https://www.upcitemdb.com")),
        Credit(
            name: "Caprasimo and Figtree fonts",
            detail: "From Google Fonts, under the SIL Open Font License 1.1. The license files are included with the app.",
            url: URL(string: "https://fonts.google.com/specimen/Figtree")),
        Credit(
            name: "Apple frameworks",
            detail: "SwiftUI, SwiftData, CloudKit, VisionKit, Vision, and Sign in with Apple, following Apple's documentation and sample code.",
            url: URL(string: "https://developer.apple.com/documentation")),
    ]

    var body: some View {
        List {
            Section {
                ForEach(credits) { credit in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(credit.name)
                            .font(Theme.Fonts.body(16, weight: .semibold))
                        Text(credit.detail)
                            .font(Theme.Fonts.body(14, relativeTo: .subheadline))
                            .foregroundStyle(Theme.Colors.textMuted)
                            .fixedSize(horizontal: false, vertical: true)
                        if let url = credit.url {
                            Link(url.host() ?? url.absoluteString, destination: url)
                                .font(Theme.Fonts.body(14, weight: .semibold))
                                .foregroundStyle(Theme.Colors.link)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .readableWidth()
        .scrollContentBackground(.hidden)
        .background(Theme.Colors.background.ignoresSafeArea())
        .foregroundStyle(Theme.Colors.text)
        .navigationTitle("Acknowledgments")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        AcknowledgmentsView()
    }
}
