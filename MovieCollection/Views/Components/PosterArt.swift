//
//  PosterArt.swift
//  MovieCollection
//
//  Purpose: Poster artwork: the user's own poster, TMDB's poster, or a
//  placeholder (a big letter on a warm colored tile) when there's neither,
//  and the shelf's poster card built on top of it.
//  Used in: Shelf grid (ShelfPosterCard), movie detail, review cards (PosterArt).
//

import SwiftUI

// MARK: - Poster source

/// Where a poster image comes from. The letter tile shows underneath while
/// an image loads, and stays if there's no image or it can't load (offline).
enum PosterSource: Equatable {
    case none
    /// The user's own poster, a JPEG saved with the title.
    case data(Data)
    /// A TMDB poster.
    case url(URL)

    /// A shelf title's poster: the user's own first, then TMDB's.
    static func of(_ title: OwnedTitle, width: PosterImage.Width = .grid) -> PosterSource {
        if let data = title.customPoster { return .data(data) }
        return PosterImage.url(path: title.posterPath, width: width).map(PosterSource.url) ?? .none
    }

    /// A catalog movie's TMDB poster, if it has one.
    static func of(_ movie: Movie, width: PosterImage.Width = .grid) -> PosterSource {
        PosterImage.url(path: movie.posterPath, width: width).map(PosterSource.url) ?? .none
    }

    /// A list entry's poster: the shelf title's if it's on the shelf, else its snapshot.
    static func of(_ entry: ListEntry, width: PosterImage.Width = .grid) -> PosterSource {
        if let title = entry.ownedTitle { return of(title, width: width) }
        return PosterImage.url(path: entry.posterPath, width: width).map(PosterSource.url) ?? .none
    }
}

// MARK: - Poster art

/// A poster image, over a warm tile with the title's letter. Each title
/// always gets the same colors, so a movie looks the same everywhere in the app.
struct PosterArt: View {
    let title: String
    let letter: String
    /// Where the letter sits vertically, from 0 (top) to 1 (bottom).
    /// Shelf cards raise it so the title text below doesn't cover it.
    var letterHeight: CGFloat = 0.5
    var source: PosterSource = .none

    var body: some View {
        letterTile
            .overlay { image }
            .clipped()
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var image: some View {
        switch source {
        case .none:
            EmptyView()
        case .data(let data):
            if let uiImage = UIImage(data: data) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
            }
        case .url(let url):
            // Cached on the phone after the first load, so the shelf scrolls smoothly and works offline.
            AsyncImage(request: Self.request(for: url), transaction: Transaction(animation: .easeOut(duration: 0.2))) { phase in
                if let image = phase.image {
                    image
                        .resizable()
                        .scaledToFill()
                        .transition(.opacity)
                }
            }
        }
    }

    private static func request(for url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        // TMDB never changes a poster at the same path, so a cached copy is always right.
        request.cachePolicy = .returnCacheDataElseLoad
        return request
    }

    private var letterTile: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let palette = PosterPalette.colors(for: title)
            ZStack {
                palette.base
                // A soft circle in the corner, the design system's "blob" decoration.
                // Drawn in a Canvas so the overhang doesn't stretch the poster's
                // accessibility frame past its edges (a positioned Circle view did).
                Canvas { context, canvasSize in
                    let diameter = canvasSize.width * 1.1
                    let center = CGPoint(x: canvasSize.width * 0.9, y: canvasSize.height * 0.12)
                    let circle = CGRect(
                        x: center.x - diameter / 2, y: center.y - diameter / 2,
                        width: diameter, height: diameter)
                    context.fill(Path(ellipseIn: circle), with: .color(palette.blob))
                }
                Text(letter)
                    // Artwork, so the letter scales with the tile, not Dynamic Type.
                    .font(.custom("Caprasimo-Regular", fixedSize: size.width * 0.55))
                    .foregroundStyle(Theme.Colors.posterTitle.opacity(0.92))
                    .position(x: size.width / 2, y: size.height * letterHeight)
            }
        }
    }
}

/// Poster tile color pairs (from the theme), picked consistently from the title.
private enum PosterPalette {
    static func colors(for title: String) -> (base: Color, blob: Color) {
        let options = Theme.Colors.posterTiles
        // A simple stable hash. Swift's built-in hashValue changes every launch.
        let hash = title.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7FFF_FFFF }
        return options[hash % options.count]
    }
}

// MARK: - Shelf poster card

/// The shelf grid card: poster art with a dark fade, the format badge,
/// a check once watched, and the title and details along the bottom.
struct ShelfPosterCard: View {
    let title: String
    let letter: String
    /// e.g. "2005 · PG-13 · Plex" or "1999 · 2/5"
    let meta: String
    let format: MediaFormat
    let isWatched: Bool
    var poster: PosterSource = .none
    /// e.g. "Blu-ray" or "VHS" for a physical copy. Defaults to the format's name.
    var formatName: String? = nil
    /// Width ÷ height. The shelf grid uses 3:4.
    var aspectRatio: CGFloat = 3 / 4
    var titleSize: CGFloat = 20

    var body: some View {
        Color.clear
            .aspectRatio(aspectRatio, contentMode: .fit)
            .overlay {
                ZStack(alignment: .bottomLeading) {
                    PosterArt(title: title, letter: letter, letterHeight: 0.36, source: poster)
                    posterFade
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title)
                            .font(Theme.Fonts.heading(titleSize, relativeTo: .title3))
                            .foregroundStyle(Theme.Colors.posterTitle)
                            .lineLimit(3)
                            .minimumScaleFactor(0.7)
                        Text(meta)
                            .font(Theme.Fonts.body(13, relativeTo: .footnote))
                            .foregroundStyle(Theme.Colors.posterMeta)
                            .lineLimit(1)
                    }
                    .padding(12)
                }
            }
            .overlay(alignment: .topLeading) {
                FormatBadge(format: format, name: formatName).padding(10)
            }
            .overlay(alignment: .topTrailing) {
                if isWatched {
                    WatchedCheck().padding(10)
                }
            }
            .clipShape(.rect(cornerRadius: Theme.Radius.poster))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.Radius.poster)
                    .strokeBorder(Theme.Colors.divider)
            }
            // The card has a fixed shape, so text growth is capped to keep it readable.
            // VoiceOver still reads the full label below.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityText)
    }

    /// The design's bottom-up dark gradient that keeps the title readable.
    private var posterFade: some View {
        LinearGradient(
            stops: [
                .init(color: Theme.Colors.posterInk.opacity(0.96), location: 0),
                .init(color: Theme.Colors.posterInk.opacity(0.55), location: 0.38),
                .init(color: Theme.Colors.posterInk.opacity(0), location: 0.65),
            ],
            startPoint: .bottom,
            endPoint: .top
        )
    }

    private var accessibilityText: String {
        var parts = [title, formatName ?? format.rawValue, meta]
        if isWatched { parts.append("Watched") }
        return parts.joined(separator: ", ")
    }
}

/// The highlight-colored circle with a check, shown on watched titles.
struct WatchedCheck: View {
    var body: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 13, weight: .heavy))
            .foregroundStyle(Theme.Colors.onHighlight)
            .frame(width: 30, height: 30)
            .background(Theme.Colors.highlight, in: Circle())
            .accessibilityHidden(true)
    }
}

// MARK: - Previews

#Preview("Shelf cards") {
    LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible())], spacing: 14) {
        ShelfPosterCard(title: "Batman Begins", letter: "B", meta: "2005 · PG-13 · Plex", format: .digital, isWatched: false)
        ShelfPosterCard(title: "The Phantom Menace", letter: "P", meta: "1999 · 2/5", format: .dvd, isWatched: true)
        ShelfPosterCard(title: "Wonder Woman", letter: "W", meta: "2017 · PG-13 · Prime", format: .streaming, isWatched: false)
        ShelfPosterCard(title: "Harry Potter and the Prisoner of Azkaban", letter: "H", meta: "2004 · PG", format: .dvd, isWatched: false)
    }
    .padding(Theme.Spacing.page)
    .themedScreen()
}

// MARK: - Your own poster

/// Prepares a photo the user picked as a poster.
nonisolated enum PosterPhoto {
    /// The longest side of a saved poster, in pixels. Sharp on the detail screen.
    static let maxDimension: CGFloat = 1200

    /// A shrunk JPEG at the photo's own shape, or nil if the data isn't an image.
    static func prepared(from data: Data) -> Data? {
        guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else { return nil }
        let scale = min(1, maxDimension / max(image.size.width, image.size.height))
        let output = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: output, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: output))
        }
        return resized.jpegData(compressionQuality: 0.85)
    }
}
