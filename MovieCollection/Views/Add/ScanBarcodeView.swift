//
//  ScanBarcodeView.swift
//  MovieCollection
//
//  Purpose: Add movies from their cases, one after another. Point the camera
//  at the barcode on the back of a DVD, Blu-ray, or 4K case (or choose a
//  photo of it). A hit pauses the camera and shows the movie to Add or
//  Cancel; either one closes the pop-up and the camera is ready for the
//  next case.
//  Used in: RootTabView (Route.scanBarcode), opened from the Add tab.
//

import PhotosUI
import SwiftUI
import Vision
import VisionKit

struct ScanBarcodeView: View {
    @State private var viewModel: BarcodeScanViewModel
    @State private var photoItem: PhotosPickerItem?
    @Environment(AppRouter.self) private var router

    init(appModel: AppViewModel) {
        _viewModel = State(initialValue: BarcodeScanViewModel(appModel: appModel))
    }

    /// Live scanning needs a supported camera (not available in the Simulator).
    private var canScanLive: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                BackButton()
                ScreenHeader(
                    title: "Scan barcodes",
                    subtitle: "Point your camera at the barcode on the back of a DVD, Blu-ray, or 4K case. Add it, then scan the next one.",
                    titleSize: 34
                )

                if !viewModel.canLookUp {
                    Text("Barcode lookup isn't available right now. You can still type titles in.")
                        .font(Theme.Fonts.body(14, relativeTo: .subheadline))
                        .foregroundStyle(Theme.Colors.textMuted)
                }

                addedBanner
                camera
                sourceButtons
            }
            .padding(.horizontal, Theme.Spacing.page)
            .padding(.top, 16)
            .padding(.bottom, 24)
            .readableWidth()
        }
        .themedScreen()
        .onChange(of: photoItem) {
            guard let photoItem else { return }
            self.photoItem = nil
            Task { await read(photoItem) }
        }
        .sheet(isPresented: isShowingResult) {
            ScanResultSheet(
                viewModel: viewModel,
                onTypeItIn: {
                    viewModel.cancel()
                    router.push(.addTitle())
                },
                onMoreDetails: { movie in
                    viewModel.cancel()
                    router.push(.addTitle(prefill: movie.key))
                }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sensoryFeedback(.success, trigger: viewModel.foundCount)
        .alert("Couldn't scan that", isPresented: errorIsShowing) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
        .animation(.snappy, value: viewModel.addedThisSession)
    }

    // MARK: - Added banner

    /// "Added The Prestige · 3 this session" with Undo, after each add.
    @ViewBuilder
    private var addedBanner: some View {
        if let lastAdded = viewModel.lastAdded {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Theme.Colors.link)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Added \(lastAdded.title)")
                        .font(Theme.Fonts.body(15, weight: .semibold, relativeTo: .subheadline))
                    Text("\(viewModel.addedThisSession) this session")
                        .font(Theme.Fonts.body(13, relativeTo: .footnote))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 8)
                Button("Undo", action: viewModel.undoLastAdd)
                    .buttonStyle(.pill(.secondary, typeface: .body, fontSize: 15, height: 38, fullWidth: false))
                    .accessibilityLabel("Undo adding \(lastAdded.title)")
            }
            .cardStyle(background: Theme.Colors.surface, padding: 14)
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    // MARK: - Camera

    @ViewBuilder
    private var camera: some View {
        if canScanLive {
            LiveBarcodeScanner(isPaused: viewModel.isPaused, onBarcode: viewModel.barcodeSeen)
                .aspectRatio(Self.cameraAspectRatio, contentMode: .fit)
                .frame(maxWidth: Self.cameraMaxWidth)
                .clipShape(.rect(cornerRadius: Theme.Radius.poster))
                .frame(maxWidth: .infinity)
                .overlay(alignment: .bottom) {
                    Text(viewModel.isPaused ? "Paused" : "Fit the barcode inside the frame")
                        .font(Theme.Fonts.body(13, weight: .semibold, relativeTo: .footnote))
                        .foregroundStyle(Theme.Colors.posterTitle)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Theme.Colors.posterInk.opacity(0.7), in: Capsule())
                        .padding(12)
                }
                .accessibilityLabel("Camera view for scanning a barcode")
        } else {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "camera.badge.ellipsis")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Theme.Colors.textMuted)
                    .accessibilityHidden(true)
                Text("Live scanning needs a camera, so it isn't available here. Choose a photo of the barcode instead.")
                    .font(Theme.Fonts.body(14, relativeTo: .subheadline))
                    .foregroundStyle(Theme.Colors.textMuted)
            }
            .cardStyle(padding: 16, bordered: true)
        }
    }

    /// Wider than tall, since barcodes are wide.
    static let cameraAspectRatio: CGFloat = 4 / 3
    static let cameraMaxWidth: CGFloat = 420

    private var sourceButtons: some View {
        HStack(spacing: 10) {
            PhotosPicker(selection: $photoItem, matching: .images) {
                Label("Choose a photo", systemImage: "photo")
            }
            .buttonStyle(.pill(.primary, typeface: .body, fontSize: 15, height: 46))

            // Only for UI tests, which have no camera.
            if AppInfo.isUITesting {
                Button("Try a sample") {
                    viewModel.clearCooldowns()
                    viewModel.barcodeSeen(FakeBarcodeLookup.sampleBarcode)
                }
                .buttonStyle(.pill(.secondary, typeface: .body, fontSize: 15, height: 46))
            }
        }
    }

    // MARK: - Helpers

    private func read(_ item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self) else {
            viewModel.errorMessage = "That photo couldn't be loaded."
            return
        }
        await viewModel.read(imageData: data)
    }

    /// Shown while a barcode is being looked up or has a result.
    /// Swiping the pop-up away counts as Cancel.
    private var isShowingResult: Binding<Bool> {
        Binding(get: { viewModel.isPaused }, set: { if !$0 { viewModel.cancel() } })
    }

    private var errorIsShowing: Binding<Bool> {
        Binding(get: { viewModel.errorMessage != nil }, set: { if !$0 { viewModel.errorMessage = nil } })
    }
}

// MARK: - Result pop-up

/// The movie a barcode matched, with Add and Cancel. Also shows the lookup
/// in progress, a title that's already on the shelf, and unknown barcodes.
private struct ScanResultSheet: View {
    @Bindable var viewModel: BarcodeScanViewModel
    let onTypeItIn: () -> Void
    let onMoreDetails: (Movie) -> Void

    @State private var isAdding = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                switch viewModel.state {
                case .scanning:
                    EmptyView()
                case .lookingUp(let code):
                    lookingUp(code)
                case .found(let match):
                    found(match)
                case .notFound(_, let reason):
                    notFound(reason)
                }
            }
            .padding(.horizontal, Theme.Spacing.page)
            .padding(.top, 28)
            .padding(.bottom, 20)
        }
        .foregroundStyle(Theme.Colors.text)
        .background(Theme.Colors.background.ignoresSafeArea())
        .animation(.snappy, value: viewModel.state)
    }

    // MARK: Looking up

    private func lookingUp(_ code: String) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ProgressView().tint(Theme.Colors.action)
                Text("Looking up \(code)…")
                    .font(Theme.Fonts.body(16, relativeTo: .body))
            }
            Button("Cancel", action: viewModel.cancel)
                .buttonStyle(.pill(.secondary, typeface: .body, fontSize: 16, height: 48))
                .accessibilityIdentifier("scanResult.cancel")
        }
    }

    // MARK: Found

    private func found(_ match: BarcodeScanViewModel.Match) -> some View {
        let movie = match.selected
        return VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 16) {
                PosterArt(title: movie.title, letter: movie.posterLetter, source: .of(movie))
                    .frame(width: 96, height: 136)
                    .clipShape(.rect(cornerRadius: Theme.Radius.md))
                VStack(alignment: .leading, spacing: 6) {
                    Text(movie.title)
                        .font(Theme.Fonts.heading(24, relativeTo: .title2))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("scanResult.title")
                    if let details = details(for: movie) {
                        Text(details)
                            .font(Theme.Fonts.body(15, relativeTo: .subheadline))
                            .foregroundStyle(Theme.Colors.textMuted)
                    }
                    Label(match.productName, systemImage: "barcode")
                        .font(Theme.Fonts.body(13, relativeTo: .footnote))
                        .foregroundStyle(Theme.Colors.textMuted)
                        .lineLimit(2)
                }
            }

            if viewModel.selectedIsOnShelf, let existing = viewModel.existingTitle {
                alreadyOnShelf(existing)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel(text: "Add it as", size: 12)
                    PhysicalMediaPicker(selection: $viewModel.physicalMedia)
                }
                if movie.kind == .tvShow {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionLabel(text: "Seasons in the box", size: 12)
                        if viewModel.seasonHint?.isCompleteSeries == true && viewModel.ownedSeasons.isEmpty {
                            Text("The complete series. Every season is added.")
                                .font(Theme.Fonts.body(13, relativeTo: .footnote))
                                .foregroundStyle(Theme.Colors.textMuted)
                        } else {
                            OwnedSeasonsPicker(
                                selection: $viewModel.ownedSeasons,
                                allSeasons: movie.trackedSeasons.map(\.number))
                        }
                    }
                }
                addAndCancel(movie)
            }

            let others = match.candidates.filter { $0.key != movie.key }
            if !others.isEmpty {
                otherMatches(others)
            }
        }
    }

    private func addAndCancel(_ movie: Movie) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button("Cancel", action: viewModel.cancel)
                    .buttonStyle(.pill(.secondary, typeface: .body, fontSize: 16, height: 50))
                    .accessibilityIdentifier("scanResult.cancel")
                Button {
                    isAdding = true
                    Task {
                        await viewModel.confirmAdd()
                        isAdding = false
                    }
                } label: {
                    if isAdding {
                        ProgressView().tint(Theme.Colors.onAction)
                    } else {
                        Text("Add")
                    }
                }
                .buttonStyle(.pill(.primary, typeface: .body, fontSize: 16, height: 50))
                .disabled(isAdding)
                .accessibilityLabel("Add \(movie.title)")
                .accessibilityIdentifier("scanResult.add")
            }
            Button("Fill in more details") { onMoreDetails(movie) }
                .font(Theme.Fonts.body(14, weight: .semibold, relativeTo: .subheadline))
                .foregroundStyle(Theme.Colors.link)
                .frame(minHeight: 44)
        }
    }

    /// "You already have this on DVD. Add another copy?"
    private func alreadyOnShelf(_ existing: OwnedTitle) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("You already have this on \(existing.copySummary).", systemImage: "checkmark.circle")
                .font(Theme.Fonts.body(15, weight: .semibold, relativeTo: .subheadline))
            VStack(alignment: .leading, spacing: 8) {
                SectionLabel(text: "Add another copy as", size: 12)
                PhysicalMediaPicker(selection: $viewModel.physicalMedia)
            }
            if existing.isShow {
                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel(text: "Seasons in the box", size: 12)
                    OwnedSeasonsPicker(selection: $viewModel.ownedSeasons, allSeasons: existing.seasonNumbers)
                }
            }
            HStack(spacing: 10) {
                Button("Scan next", action: viewModel.cancel)
                    .buttonStyle(.pill(.secondary, typeface: .body, fontSize: 16, height: 50))
                    .accessibilityIdentifier("scanResult.scanNext")
                Button("Add another copy") { viewModel.confirmAddCopy() }
                    .buttonStyle(.pill(.primary, typeface: .body, fontSize: 16, height: 50))
                    .accessibilityIdentifier("scanResult.addCopy")
            }
        }
    }

    /// Other titles the barcode might be, so a wrong guess is one tap to fix.
    private func otherMatches(_ movies: [Movie]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: "Not this one?", size: 12)
            ForEach(movies, id: \.key) { movie in
                Button {
                    viewModel.select(movie)
                } label: {
                    HStack(spacing: 12) {
                        PosterArt(title: movie.title, letter: movie.posterLetter, source: .of(movie))
                            .frame(width: 34, height: 48)
                            .clipShape(.rect(cornerRadius: Theme.Radius.sm))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(movie.title)
                                .font(Theme.Fonts.body(15, weight: .semibold, relativeTo: .subheadline))
                            let detail = [movie.kindTag, movie.year.map(String.init)].compactMap { $0 }.joined(separator: " · ")
                            if !detail.isEmpty {
                                Text(detail)
                                    .font(Theme.Fonts.body(13, relativeTo: .footnote))
                                    .foregroundStyle(Theme.Colors.textMuted)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Pick \(movie.title)\(movie.year.map { ", \($0)" } ?? "")")
            }
        }
    }

    // MARK: Not found

    private func notFound(_ reason: String?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("We couldn't find that barcode")
                .font(Theme.Fonts.heading(22, relativeTo: .title3))
            Text(reason ?? "It may be too new or too rare for the barcode database. You can type the title in instead.")
                .font(Theme.Fonts.body(15, relativeTo: .subheadline))
                .foregroundStyle(Theme.Colors.textMuted)
            HStack(spacing: 10) {
                Button("Type it in", action: onTypeItIn)
                    .buttonStyle(.pill(.secondary, typeface: .body, fontSize: 16, height: 50))
                Button("Scan next", action: viewModel.cancel)
                    .buttonStyle(.pill(.primary, typeface: .body, fontSize: 16, height: 50))
                    .accessibilityIdentifier("scanResult.scanNext")
            }
        }
    }

    /// "2006 · Christopher Nolan"
    private func details(for movie: Movie) -> String? {
        let parts = [movie.year.map(String.init), movie.director.isEmpty ? nil : movie.director].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

// MARK: - Live camera scanner

/// VisionKit's live scanner, looking for retail barcodes only. It stops while
/// a result is showing and starts again when the result closes.
private struct LiveBarcodeScanner: UIViewControllerRepresentable {
    let isPaused: Bool
    let onBarcode: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        context.coordinator.onBarcode = onBarcode
        if isPaused, scanner.isScanning {
            scanner.stopScanning()
        } else if !isPaused, !scanner.isScanning {
            try? scanner.startScanning()
        }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onBarcode: onBarcode) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var onBarcode: (String) -> Void

        init(onBarcode: @escaping (String) -> Void) {
            self.onBarcode = onBarcode
        }

        private func report(_ items: [RecognizedItem]) {
            for item in items {
                if case .barcode(let barcode) = item, let payload = barcode.payloadStringValue {
                    onBarcode(payload)
                }
            }
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            report(addedItems)
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didUpdate updatedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            // A barcode still in view after its cool-down ends is reported here.
            report(updatedItems)
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            report([item])
        }
    }
}

#Preview {
    let appModel = AppViewModel.preview()
    NavigationStack {
        ScanBarcodeView(appModel: appModel)
    }
    .environment(appModel)
    .environment(AppRouter())
    .task { await appModel.start() }
}
