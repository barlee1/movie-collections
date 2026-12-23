//
//  BarcodeScanViewModel.swift
//  MovieCollection
//
//  Purpose: Finds the movie for the barcode on a DVD, Blu-ray, or 4K case,
//  live from the camera or from a photo. The barcode number is looked up on
//  UPCitemdb, and the product name is matched to the catalog and TMDB. A hit
//  pauses the camera and shows one result to Add or Cancel; either one
//  resets the scanner for the next case.
//  Used in: ScanBarcodeView.
//

import Foundation
import Observation
import SwiftData
import Vision

@Observable
final class BarcodeScanViewModel {

    /// One barcode's result: the movies its product name matched, and the
    /// one picked to add (the best match until the user picks another).
    struct Match: Equatable {
        let code: String
        /// e.g. "The Prestige (Blu-ray) [Widescreen]"
        let productName: String
        let candidates: [Movie]
        var selected: Movie
    }

    /// Where the scanner stands. The camera only looks for barcodes while `.scanning`.
    enum ScanState: Equatable {
        case scanning
        case lookingUp(code: String)
        case found(Match)
        /// `reason` explains a failed lookup (no connection, too many scans today).
        case notFound(code: String, reason: String? = nil)
    }

    private(set) var state: ScanState = .scanning
    /// The kind of disc to add it as, guessed from the product name and changeable.
    var physicalMedia: PhysicalMedia = .dvd
    /// For a show: the seasons in the box, read from the product name.
    var ownedSeasons: [Int] = []
    /// What the product name said about seasons, if anything.
    private(set) var seasonHint: BarcodeTitle.SeasonHint?
    var errorMessage: String?

    /// How many titles were added since the scanner opened.
    private(set) var addedThisSession = 0
    /// The last title added, for the Undo banner.
    private(set) var lastAdded: (id: PersistentIdentifier, title: String)?
    /// Goes up with each barcode found, so the view can play a haptic.
    private(set) var foundCount = 0

    /// How long a barcode that was just handled is ignored, so the case still
    /// in front of the camera doesn't open the pop-up again straight away.
    static let cooldown: Duration = .seconds(2)
    /// Barcodes handled recently, and when each may be read again.
    @ObservationIgnored private var cooldownUntil: [String: ContinuousClock.Instant] = [:]
    @ObservationIgnored private let clock = ContinuousClock()

    private let appModel: AppViewModel

    init(appModel: AppViewModel) {
        self.appModel = appModel
    }

    // MARK: - State

    /// True while a result is showing, so the camera pauses.
    var isPaused: Bool { state != .scanning }

    var match: Match? {
        if case .found(let match) = state { return match }
        return nil
    }

    /// Whether the picked movie is already on the shelf.
    var selectedIsOnShelf: Bool {
        guard let match else { return false }
        return appModel.isOnShelf(catalogID: match.selected.id, kind: match.selected.kind)
    }

    /// The shelf title the picked movie already is, for "Add another copy".
    var existingTitle: OwnedTitle? {
        guard let match else { return nil }
        return appModel.existingTitle(for: match.selected).flatMap { $0.isOnShelf ? $0 : nil }
    }

    /// Adds the scanned disc as another copy of a title the user already has, then resets.
    @discardableResult
    func confirmAddCopy() -> Bool {
        guard let existing = existingTitle else { return false }
        var draft = CopyDraft(format: .dvd, physicalMedia: physicalMedia)
        if existing.isShow {
            draft.ownedSeasons = (seasonHint?.isCompleteSeries == true && ownedSeasons.isEmpty)
                ? existing.seasonNumbers : ownedSeasons.sorted()
        }
        guard appModel.addCopy(draft, to: existing) != nil else {
            errorMessage = appModel.errorMessage ?? "Couldn't add another copy of \(existing.title)."
            return false
        }
        addedThisSession += 1
        resume()
        return true
    }

    /// Whether barcodes can be looked up at all (a lookup service is set up).
    var canLookUp: Bool { appModel.barcodeLookup != nil }

    // MARK: - Scanning

    /// A barcode seen by the live camera. Ignored while a result is showing
    /// or during the cool-down after that same barcode was handled.
    func barcodeSeen(_ payload: String) {
        guard state == .scanning, let code = BarcodeTitle.retailCode(payload) else { return }
        if let until = cooldownUntil[code], clock.now < until { return }
        // Pause straight away, so another barcode can't start a second lookup.
        state = .lookingUp(code: code)
        Task { await lookUp(barcode: code) }
    }

    /// Looks up a barcode and shows the movies its product name matches.
    func lookUp(barcode code: String) async {
        guard let lookup = appModel.barcodeLookup else { return }
        state = .lookingUp(code: code)
        foundCount += 1
        do {
            let names = try await lookup.productNames(for: code)
            guard let first = names.first else {
                state = .notFound(code: code)
                return
            }
            let found = await movies(forProductNames: names)
            // The user may have cancelled while the lookup was running.
            guard state == .lookingUp(code: code) else { return }
            guard let best = found.first else {
                state = .notFound(code: code)
                return
            }
            physicalMedia = BarcodeTitle.physicalMedia(fromProductName: first)
            seasonHint = names.lazy.compactMap(BarcodeTitle.seasons(fromProductName:)).first
            ownedSeasons = seasonHint?.seasons ?? []
            state = .found(Match(code: code, productName: first, candidates: found, selected: best))
        } catch {
            guard state == .lookingUp(code: code) else { return }
            state = .notFound(code: code, reason: error.localizedDescription)
        }
    }

    /// Catalog and TMDB movies for product names like "Inception (Blu-ray)", best first.
    private func movies(forProductNames names: [String]) async -> [Movie] {
        var seen: Set<String> = []
        var candidates: [Movie] = []
        for name in names.prefix(2) {
            let title = BarcodeTitle.clean(name)
            guard title.count >= 2, seen.insert(title.lowercased()).inserted else { continue }
            for movie in await appModel.searchMovies(title, limit: 8) where !candidates.contains(where: { $0.key == movie.key }) {
                candidates.append(movie)
            }
        }
        let ranked = CoverMatcher.rankMovies(for: Array(seen), in: candidates)
        let found = ranked.isEmpty ? Array(candidates.prefix(3)) : ranked
        // A box set that names seasons is a show: shows go first.
        guard names.contains(where: { BarcodeTitle.seasons(fromProductName: $0) != nil }) else { return found }
        let shows = (ranked.isEmpty ? candidates : ranked).filter { $0.kind == .tvShow }
        return shows + found.filter { $0.kind != .tvShow }
    }

    /// Reads the barcode in a photo of a case.
    func read(imageData: Data) async {
        guard state == .scanning else { return }
        do {
            guard let payload = try await BarcodeImageReader.barcode(in: imageData),
                let code = BarcodeTitle.retailCode(payload)
            else {
                errorMessage = "We couldn't find a barcode in that photo. Try a closer, sharper shot of the back of the case."
                return
            }
            await lookUp(barcode: code)
        } catch {
            errorMessage = "Couldn't read that photo: \(error.localizedDescription)"
        }
    }

    // MARK: - The result pop-up

    /// Picks a different match ("Not this one?").
    func select(_ movie: Movie) {
        guard var match else { return }
        match.selected = movie
        state = .found(match)
    }

    /// Adds the picked movie to the shelf as a physical copy, then resets.
    /// Returns false (with `errorMessage` set) if it couldn't be saved.
    @discardableResult
    func confirmAdd() async -> Bool {
        guard let match, !selectedIsOnShelf else { return false }
        let movie = await appModel.fullDetails(for: match.selected)
        // The pop-up may have been dismissed while details were loading.
        guard self.match?.code == match.code else { return false }
        appModel.remember(movie)
        let title = OwnedTitle(movie: movie, format: .dvd)
        title.physicalMedia = physicalMedia
        if movie.kind == .tvShow {
            let allSeasons = movie.trackedSeasons.map(\.number)
            title.ownedSeasons = (seasonHint?.isCompleteSeries == true && ownedSeasons.isEmpty)
                ? allSeasons : ownedSeasons.sorted()
        }
        guard appModel.add(title) else {
            errorMessage = appModel.errorMessage ?? "Couldn't add \(movie.title)."
            return false
        }
        addedThisSession += 1
        lastAdded = (title.persistentModelID, title.title)
        resume()
        return true
    }

    /// Closes the result without adding anything, and resets.
    func cancel() {
        resume()
    }

    /// Takes back the last title added from the scanner.
    func undoLastAdd() {
        guard let lastAdded else { return }
        if let title = appModel.title(with: lastAdded.id), appModel.remove(title) {
            addedThisSession = max(0, addedThisSession - 1)
        }
        self.lastAdded = nil
    }

    /// Back to scanning. The barcode that was just handled waits out the cool-down.
    func resume() {
        switch state {
        case .lookingUp(let code), .notFound(let code, _):
            cooldownUntil[code] = clock.now.advanced(by: Self.cooldown)
        case .found(let match):
            cooldownUntil[match.code] = clock.now.advanced(by: Self.cooldown)
        case .scanning:
            break
        }
        state = .scanning
        physicalMedia = .dvd
        ownedSeasons = []
        seasonHint = nil
    }

    /// Forgets the cool-downs, so tests can scan the same barcode again at once.
    func clearCooldowns() {
        cooldownUntil = [:]
    }
}

/// Reads retail barcodes in a photo, on the phone with Vision.
nonisolated enum BarcodeImageReader {
    /// The first retail barcode (UPC or EAN) in an image, if there is one.
    @concurrent
    static func barcode(in imageData: Data) async throws -> String? {
        var request = DetectBarcodesRequest()
        request.symbologies = [.ean13, .ean8, .upce]
        let observations = try await request.perform(on: imageData)
        return observations.compactMap(\.payloadString).first
    }
}
