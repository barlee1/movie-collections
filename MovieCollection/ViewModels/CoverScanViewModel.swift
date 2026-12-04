//
//  CoverScanViewModel.swift
//  MovieCollection
//
//  Purpose: Finds the movie for a DVD or Blu-ray case, live from the camera or
//  from a photo. The barcode on the back comes first: its number is looked up
//  on UPCitemdb, and the product name is matched to the catalog and TMDB.
//  Without a barcode, the title is read off the front with Apple's Vision
//  framework on the phone, and only the read text is searched.
//  Used in: ScanCoverView.
//

import Foundation
import Observation
import Vision

@Observable
final class CoverScanViewModel {
    /// The text lines read from the cover, top to bottom.
    private(set) var recognizedLines: [String] = []
    /// Best catalog matches for the recognized text, best first.
    private(set) var matches: [Movie] = []
    private(set) var isReading = false
    /// True once something has been read, so "no match" can be shown.
    private(set) var hasScanned = false
    var errorMessage: String?

    /// Where a barcode lookup stands.
    enum BarcodeStatus: Equatable {
        case none
        case lookingUp(String)
        /// The product name the barcode belongs to, e.g. "Inception (Blu-ray)".
        case found(code: String, productName: String)
        case notFound(String)
    }

    private(set) var barcodeStatus: BarcodeStatus = .none
    /// Barcodes already looked up this visit, so the camera doesn't repeat them.
    @ObservationIgnored private var lookedUpBarcodes: Set<String> = []
    /// True while barcode matches are showing, so live text doesn't replace them.
    private var hasBarcodeMatches: Bool {
        if case .found = barcodeStatus { return !matches.isEmpty }
        return false
    }

    private let appModel: AppViewModel

    init(appModel: AppViewModel) {
        self.appModel = appModel
    }

    /// The pending TMDB lookup for live camera text, replaced as the text changes.
    @ObservationIgnored private var onlineSearch: Task<Void, Never>?

    /// Text arriving continuously from the live camera scanner.
    func updateLiveText(_ lines: [String]) {
        guard !hasBarcodeMatches, lines != recognizedLines else { return }
        recognizedLines = lines
        hasScanned = !lines.isEmpty
        // Keep the last good matches while the camera briefly loses the text.
        let newMatches = CoverMatcher.rankMovies(for: lines, in: appModel.catalog)
        if !newMatches.isEmpty {
            onlineSearch?.cancel()
            matches = newMatches
        } else if appModel.hasOnlineCatalog, !lines.isEmpty {
            // Wait for the camera to settle on the text before asking TMDB.
            onlineSearch?.cancel()
            onlineSearch = Task {
                try? await Task.sleep(for: .milliseconds(800))
                guard !Task.isCancelled else { return }
                let online = await onlineMatches(for: lines)
                guard !Task.isCancelled, lines == recognizedLines, !online.isEmpty else { return }
                matches = online
            }
        }
    }

    /// A barcode seen by the live camera. Each one is looked up once.
    func updateBarcode(_ payload: String) {
        guard let code = BarcodeTitle.retailCode(payload), !lookedUpBarcodes.contains(code) else { return }
        lookedUpBarcodes.insert(code)
        onlineSearch?.cancel()
        Task { await lookUp(barcode: code) }
    }

    /// Looks up a barcode and shows the movies its product name matches.
    func lookUp(barcode code: String) async {
        guard let lookup = appModel.barcodeLookup else { return }
        barcodeStatus = .lookingUp(code)
        hasScanned = true
        do {
            let names = try await lookup.productNames(for: code)
            guard let first = names.first else {
                barcodeStatus = .notFound(code)
                return
            }
            let found = await movies(forProductNames: names)
            barcodeStatus = .found(code: code, productName: first)
            if !found.isEmpty { matches = found }
        } catch {
            barcodeStatus = .notFound(code)
            errorMessage = error.localizedDescription
        }
    }

    /// Catalog and TMDB movies for product names like "Inception (Blu-ray)".
    private func movies(forProductNames names: [String]) async -> [Movie] {
        var seen: Set<String> = []
        var candidates: [Movie] = []
        for name in names.prefix(2) {
            let title = BarcodeTitle.clean(name)
            guard title.count >= 2, seen.insert(title.lowercased()).inserted else { continue }
            for movie in await appModel.searchMovies(title, limit: 8) where !candidates.contains(where: { $0.id == movie.id }) {
                candidates.append(movie)
            }
        }
        let titles = Array(seen)
        let ranked = CoverMatcher.rankMovies(for: titles, in: candidates)
        return ranked.isEmpty ? Array(candidates.prefix(3)) : ranked
    }

    /// Reads a photo of a case (any image format Vision understands): the
    /// barcode if there is one, otherwise the cover text.
    func read(imageData: Data) async {
        isReading = true
        defer { isReading = false }
        if appModel.barcodeLookup != nil,
            let payload = try? await CoverTextReader.barcode(in: imageData),
            let code = BarcodeTitle.retailCode(payload)
        {
            lookedUpBarcodes.insert(code)
            await lookUp(barcode: code)
            if !matches.isEmpty { return }
        }
        do {
            let lines = try await CoverTextReader.lines(in: imageData)
            recognizedLines = lines
            matches = CoverMatcher.rankMovies(for: lines, in: appModel.catalog)
            if matches.isEmpty {
                matches = await onlineMatches(for: lines)
            }
            hasScanned = true
        } catch {
            errorMessage = "Couldn't read that photo: \(error.localizedDescription)"
        }
    }

    /// How many lines of cover text to search TMDB with. Titles are usually
    /// near the top; the rest tends to be taglines and credits.
    static let onlineSearchLineLimit = 3

    /// TMDB movies matching the cover text, ranked the same way as bundled matches.
    private func onlineMatches(for lines: [String]) async -> [Movie] {
        guard appModel.hasOnlineCatalog else { return [] }
        let queries = lines.filter { $0.filter(\.isLetter).count >= 3 }.prefix(Self.onlineSearchLineLimit)
        var candidates: [Movie] = []
        for query in queries {
            for movie in await appModel.searchMovies(query) where !candidates.contains(where: { $0.id == movie.id }) {
                candidates.append(movie)
            }
        }
        return CoverMatcher.rankMovies(for: lines, in: candidates)
    }

    func isOnShelf(_ movie: Movie) -> Bool {
        appModel.isOnShelf(catalogID: movie.id)
    }

    func reset() {
        onlineSearch?.cancel()
        recognizedLines = []
        matches = []
        hasScanned = false
        barcodeStatus = .none
        lookedUpBarcodes = []
    }
}

/// On-device text recognition with Vision.
nonisolated enum CoverTextReader {
    /// The lines of text in an image, in reading order.
    @concurrent
    static func lines(in imageData: Data) async throws -> [String] {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        // Titles are often stylized; language correction helps read them as words.
        request.usesLanguageCorrection = true
        let observations = try await request.perform(on: imageData)
        return observations.map(\.transcript).filter { !$0.trimmed.isEmpty }
    }

    /// The first retail barcode (UPC or EAN) in an image, if there is one.
    @concurrent
    static func barcode(in imageData: Data) async throws -> String? {
        var request = DetectBarcodesRequest()
        request.symbologies = [.ean13, .ean8, .upce]
        let observations = try await request.perform(on: imageData)
        return observations.compactMap(\.payloadString).first
    }
}
