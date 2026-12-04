//
//  BarcodeLookup.swift
//  MovieCollection
//
//  Purpose: Turns the barcode on a DVD or Blu-ray case into a movie title.
//  Barcodes are just product numbers, so they're looked up on UPCitemdb's
//  free trial service (no account, about 100 lookups a day per device). Only
//  the barcode number is sent. Product names like "Inception (Blu-ray +
//  DVD, Widescreen)" are cleaned to "Inception" before matching the catalog.
//  Used in: CoverScanViewModel.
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

    /// A product name cleaned to just the movie title, e.g.
    /// "Inception (Blu-ray + DVD) [Widescreen]" → "Inception".
    static func clean(_ productName: String) -> String {
        var text = productName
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

    /// Only the digits of a retail barcode (UPC-A, UPC-E, EAN-8, or EAN-13), or nil.
    static func retailCode(_ payload: String) -> String? {
        let digits = payload.filter(\.isNumber)
        return [8, 12, 13].contains(digits.count) && digits.count == payload.count ? digits : nil
    }
}

/// For previews and tests: knows a few barcodes, never uses the network.
nonisolated struct FakeBarcodeLookup: BarcodeLookingUp {
    var products: [String: [String]] = [:]

    func productNames(for barcode: String) async throws -> [String] {
        products[barcode] ?? []
    }
}
