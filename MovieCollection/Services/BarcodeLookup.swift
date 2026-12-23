//
//  BarcodeLookup.swift
//  MovieCollection
//
//  Purpose: Turns the barcode on a DVD or Blu-ray case into a movie title.
//  Barcodes are just product numbers, so they're looked up on UPCitemdb's
//  free trial service (no account, about 100 lookups a day per device). Only
//  the barcode number is sent. Product names like "Inception (Blu-ray +
//  DVD, Widescreen)" are cleaned to "Inception" before matching the catalog.
//  Used in: BarcodeScanViewModel.
//

import Foundation

nonisolated protocol BarcodeLookingUp: Sendable {
    /// Product names for a barcode, best first. Empty if it isn't known.
    func productNames(for barcode: String) async throws -> [String]
}

nonisolated enum BarcodeLookupError: LocalizedError {
    case tooManyLookups
    case badResponse(Int)

    var errorDescription: String? {
        switch self {
        case .tooManyLookups: "That's a lot of scans for one day. Try again tomorrow, or type the title in."
        case .badResponse(let status): "The barcode lookup didn't work (error \(status))."
        }
    }
}

nonisolated struct UPCItemDBClient: BarcodeLookingUp {
    static let lookupURL = URL(string: "https://api.upcitemdb.com/prod/trial/lookup")!

    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func productNames(for barcode: String) async throws -> [String] {
        var components = URLComponents(url: Self.lookupURL, resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "upc", value: barcode)]
        guard let url = components?.url else { return [] }
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 12
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 429 { throw BarcodeLookupError.tooManyLookups }
        // An unknown barcode comes back as 404 or as an empty list.
        if status == 404 { return [] }
        guard (200..<300).contains(status) else { throw BarcodeLookupError.badResponse(status) }
        return try Self.parse(data)
    }

    private struct Response: Decodable {
        struct Item: Decodable { let title: String? }
        let items: [Item]?
    }

    static func parse(_ data: Data) throws -> [String] {
        let response = try JSONDecoder().decode(Response.self, from: data)
        return (response.items ?? []).compactMap(\.title).filter { !$0.trimmed.isEmpty }
    }
}

nonisolated enum BarcodeTitle {
    /// Words that describe the disc, not the movie.
    private static let packagingWords = [
        "blu-ray", "blu ray", "bluray", "dvd", "4k", "ultra hd", "uhd", "hd", "digital", "digital copy", "widescreen",
        "full screen", "fullscreen", "special edition", "collector's edition", "collectors edition", "anniversary edition",
        "extended edition", "director's cut", "steelbook", "combo pack", "2-disc", "two-disc", "3-disc", "region 1",
        "region a", "ws", "fs", "with slipcover", "slipcover", "includes digital",
    ]

    /// Which seasons a TV box set holds, read from its product name.
    struct SeasonHint: Equatable, Sendable {
        /// The season numbers named, like [1, 2, 3, 4, 5] for "Seasons 1-5".
        var seasons: [Int] = []
        /// "The Complete Series": every season, whatever TMDB says that is.
        var isCompleteSeries = false

        /// The seasons to record once the show's seasons are known.
        func ownedSeasons(allSeasons: [Int]) -> [Int] {
            isCompleteSeries && !allSeasons.isEmpty ? allSeasons : seasons
        }
    }

    private static let ordinals = [
        "first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth", "tenth",
        "eleventh", "twelfth", "thirteenth", "fourteenth", "fifteenth",
    ]

    /// Phrases that name seasons, removed when cleaning the title.
    private static let seasonPatterns = [
        #"(?i)\b(?:the\s+)?complete\s+(?:tv\s+)?(?:series|collection)\b"#,
        #"(?i)\b(?:the\s+)?(?:complete\s+)?seasons?\s+\d+\s*(?:-|–|—|to|through|thru|&|and)\s*\d+\b"#,
        #"(?i)\b(?:the\s+)?(?:complete\s+)?season\s+\d+\b"#,
        #"(?i)\b(?:the\s+)?(?:complete\s+)?(?:"# + ordinals.joined(separator: "|") + #")\s+season\b"#,
    ]

    /// The seasons a product name says it holds, or nil if it names none:
    /// "Breaking Bad: Season 3" → [3], "Friends Seasons 1-5" → 1 through 5,
    /// "The Complete Second Season" → [2], "Lost: The Complete Series" → every season.
    static func seasons(fromProductName productName: String) -> SeasonHint? {
        let name = productName.lowercased()
        func groups(_ pattern: String) -> [String]? {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                let match = regex.firstMatch(in: name, range: NSRange(name.startIndex..., in: name))
            else { return nil }
            return (1..<match.numberOfRanges).compactMap { Range(match.range(at: $0), in: name).map { String(name[$0]) } }
        }
        if groups(#"\bcomplete\s+(?:tv\s+)?(?:series|collection)\b"#) != nil {
            return SeasonHint(isCompleteSeries: true)
        }
        if let parts = groups(#"\bseasons?\s+(\d+)\s*(-|–|—|to|through|thru|&|and)\s*(\d+)\b"#), parts.count == 3,
            let first = Int(parts[0]), let last = Int(parts[2]), first <= last, last - first < 50
        {
            // "1 & 2" names two seasons; "1-5" is a range.
            let seasons = ["&", "and"].contains(parts[1]) ? [first, last] : Array(first...last)
            return SeasonHint(seasons: seasons)
        }
        if let parts = groups(#"\bseason\s+(\d+)\b"#), let number = parts.first.flatMap({ Int($0) }) {
            return SeasonHint(seasons: [number])
        }
        if let parts = groups(#"\b("# + ordinals.joined(separator: "|") + #")\s+season\b"#),
            let word = parts.first, let index = ordinals.firstIndex(of: word)
        {
            return SeasonHint(seasons: [index + 1])
        }
        return nil
    }

    /// A product name cleaned to just the movie or show title, e.g.
    /// "Inception (Blu-ray + DVD) [Widescreen]" → "Inception", and
    /// "Breaking Bad: The Complete Series" → "Breaking Bad".
    static func clean(_ productName: String) -> String {
        var text = productName
        for pattern in seasonPatterns {
            text = text.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
        // Anything in brackets or parentheses is almost always format details.
        text = text.replacingOccurrences(of: #"\s*[\(\[\{][^\)\]\}]*[\)\]\}]"#, with: " ", options: .regularExpression)
        // "Inception - Blu-ray" or "Inception: 4K Ultra HD"
        for separator in [" - ", " – ", " — ", " | "] {
            if let range = text.range(of: separator) {
                let after = text[range.upperBound...].lowercased()
                if packagingWords.contains(where: { after.contains($0) }) { text = String(text[..<range.lowerBound]) }
            }
        }
        for word in packagingWords.sorted(by: { $0.count > $1.count }) {
            text = text.replacingOccurrences(
                of: #"(?i)\b"# + NSRegularExpression.escapedPattern(for: word) + #"\b"#, with: " ", options: .regularExpression)
        }
        text = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return text.trimmingCharacters(in: CharacterSet(charactersIn: " -–—:,+/|").union(.whitespaces))
    }

    /// The kind of disc a product name describes, e.g. "Inception (4K Ultra HD)" → 4K.
    /// Combo packs count as the best disc in the box. DVD when nothing is said.
    static func physicalMedia(fromProductName productName: String) -> PhysicalMedia {
        let name = productName.lowercased()
        if ["4k", "ultra hd", "uhd"].contains(where: name.contains) { return .uhd4K }
        if ["blu-ray", "blu ray", "bluray"].contains(where: name.contains) { return .bluRay }
        if name.range(of: #"\bvhs\b"#, options: .regularExpression) != nil { return .vhs }
        return .dvd
    }

    /// Only the digits of a retail barcode (UPC-A, UPC-E, EAN-8, or EAN-13), or nil.
    static func retailCode(_ payload: String) -> String? {
        let digits = payload.filter(\.isNumber)
        return [8, 12, 13].contains(digits.count) && digits.count == payload.count ? digits : nil
    }
}

/// For previews and tests: knows a few barcodes, never uses the network.
nonisolated struct FakeBarcodeLookup: BarcodeLookingUp {
    var products: [String: [String]] = [:]

    /// The Prestige on Blu-ray, used by UI tests and the scanner's sample button.
    static let sampleBarcode = "883929106991"
    static let sample = FakeBarcodeLookup(products: [sampleBarcode: ["The Prestige (Blu-ray) [Widescreen]"]])

    func productNames(for barcode: String) async throws -> [String] {
        products[barcode] ?? []
    }
}
