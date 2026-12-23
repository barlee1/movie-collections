//
//  TitleDetailView.swift
//  MovieCollection
//
//  Purpose: One title's detail screen: the format at the top, poster, quick
//  actions (Loan out or Mark returned, Add to list, Watch trailer), one box
//  for everyone's watches and stars (you first, then each family member),
//  location, tags, "Own it instead" for Streaming titles, the overview, and
//  the details, plus Edit (a full-screen form). From Tonight it also shows
//  "Tonight's pick" and "Pick another".
//  Used in: RootTabView (Route.titleDetail).
//

import PhotosUI
import SwiftData
import SwiftUI

struct TitleDetailView: View {
    @State private var viewModel: TitleDetailViewModel
    @Environment(AppRouter.self) private var router
    @Environment(TonightViewModel.self) private var tonight
    /// Regular width (iPad, or a wide window) puts the details and the
    /// progress side by side.
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.usesWideLayout) private var usesWideLayout
    /// Watch history shows the newest few until "See all" is tapped.
    @State private var showsAllWatches = false
    /// A photo picked to use as the poster.
    @State private var posterPhoto: PhotosPickerItem?
    @State private var isPickingPosterPhoto = false
    @State private var isTakingPosterPhoto = false
    /// How many watches show before "See all".
    private static let collapsedWatchCount = 3

    init(titleID: PersistentIdentifier, fromTonight: Bool, appModel: AppViewModel) {
        _viewModel = State(initialValue: TitleDetailViewModel(titleID: titleID, fromTonight: fromTonight, appModel: appModel))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if let title = viewModel.title {
                    content(for: title)
                } else {
                    Text("This title is no longer in your collection.")
                        .font(Theme.Fonts.body(16))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
            }
            .padding(.horizontal, usesWideLayout ? 36 : 24)
            .padding(.top, usesWideLayout ? 16 : 4)
            .padding(.bottom, 32)
            .readableWidth(Theme.Layout.wideWidth)
        }
        .themedScreen()
        .sheet(isPresented: $viewModel.isEditingNotes) {
            if let title = viewModel.title {
                TitleNotesSheet(titleName: title.title, notes: title.notes) { viewModel.saveNotes($0) }
            }
        }
        // Just the review: stars and a note.
        .sheet(isPresented: $viewModel.isWritingNote) {
            if let title = viewModel.title {
                ReviewNoteSheet(titleName: title.title, rating: viewModel.rating, note: viewModel.reviewNote) { rating, note in
                    viewModel.saveNote(rating: rating, note: note)
                }
            }
        }
        .sheet(isPresented: $viewModel.isShowingWatchSheet) {
            if let title = viewModel.title {
                let watch = viewModel.editingWatch
                WatchSheet(
                    titleName: title.title, watch: watch, family: viewModel.appModel.familyMembers, member: viewModel.loggingFor
                ) { date, precision, note, viewers in
                    viewModel.saveWatch(date: date, precision: precision, note: note, viewers: viewers)
                } onDelete: {
                    if let watch { viewModel.deleteWatch(watch) }
                }
            }
        }
        // Right after a one-tap Watched: when was it? Skipping keeps it unknown.
        .sheet(item: $viewModel.datingWatch) { watch in
            WatchDateSheet(titleName: viewModel.title?.title ?? "it") { date, precision in
                viewModel.saveDate(date, precision: precision, for: watch)
            }
        }
        .sheet(isPresented: $viewModel.isPickingTags) {
            if let title = viewModel.title {
                TagPickerSheet(selected: title.sortedTags) { viewModel.setTags($0) }
            }
        }
        .sheet(item: $viewModel.movingCopy) { ref in
            MoveDiscSheet(
                title: ref.copy, locations: viewModel.appModel.locations, startsLoanedOut: viewModel.moveStartsLoanedOut
            ) { location, borrower, date, dueBack in
                viewModel.appModel.move(ref.copy, to: location, loanedTo: borrower, on: date, dueBack: dueBack)
            }
        }
        .sheet(item: $viewModel.editingCopy) { editing in
            if let title = viewModel.title {
                CopyEditorSheet(
                    titleName: title.title,
                    copy: editing.copy,
                    allSeasons: title.isShow ? title.seasonNumbers : nil,
                    locations: viewModel.appModel.locations
                ) { draft in
                    viewModel.saveCopy(draft, editing: editing.copy)
                }
            }
        }
        // Everything about the title, as a full-screen form.
        .onChange(of: viewModel.isEditing) { _, isEditing in
            guard isEditing else { return }
            viewModel.isEditing = false
            router.push(.editTitle(viewModel.titleID, startWithReview: viewModel.editStartsWithReview))
        }
    }

    // MARK: - Header

    private var header: some View {
        // One row when it fits; otherwise the tags move under Back and Edit.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                BackButton()
                Spacer(minLength: 8)
                headerTags
                editButton
            }
            VStack(spacing: 10) {
                HStack {
                    BackButton()
                    Spacer()
                    editButton
                }
                HStack(spacing: 8) { headerTags }
                    .frame(maxWidth: .infinity)
            }
        }
    }

    /// How you have it ("DVD", "Streaming · Netflix"), and "Tonight's pick" from Tonight.
    @ViewBuilder
    private var headerTags: some View {
        if let title = viewModel.title {
            TagView(text: viewModel.formatText, style: title.bestCopy.format.tagStyle, systemImage: title.bestCopy.formatSystemImage)
                .fixedSize()
                .accessibilityLabel("Format: \(viewModel.formatText)")
        }
        if viewModel.fromTonight {
            TagView(text: "Tonight's pick", style: .main)
                .fixedSize()
        }
    }

    @ViewBuilder
    private var editButton: some View {
        if viewModel.title != nil {
            Button("Edit") { viewModel.startEditing() }
                .buttonStyle(.pill(.secondary, fontSize: 15, height: 40, fullWidth: false))
                .fixedSize()
        }
    }

    // MARK: - Content

    /// Regular width (iPad, or a wide window) splits the screen into two columns.
    private var isTwoColumn: Bool { horizontalSizeClass == .regular }

    /// The iPhone's single column centers the poster as a hero. In two columns,
    /// the poster, genres, and actions line up on the left.
    private var overviewAlignment: Alignment { isTwoColumn ? .leading : .center }

    @ViewBuilder
    private func content(for title: OwnedTitle) -> some View {
        if isTwoColumn {
            HStack(alignment: .top, spacing: usesWideLayout ? 56 : 40) {
                VStack(alignment: .leading, spacing: 20) {
                    hero(for: title)
                    place(for: title)
                    tags(for: title)
                    notes(for: title)
                    about(for: title)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                VStack(alignment: .leading, spacing: 20) { activity(for: title) }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        } else {
            hero(for: title)
            people(for: title)
            place(for: title)
            tags(for: title)
            notes(for: title)
            ownItAndPickAnother(for: title)
            about(for: title)
        }
    }

    /// The poster, genres and runtime, and the quick actions.
    @ViewBuilder
    private func hero(for title: OwnedTitle) -> some View {
        PosterArt(title: title.title, letter: title.posterLetter, letterHeight: 0.45, source: .of(title, width: .detail))
            // iPad gets a poster sized for the bigger screen.
            .frame(width: usesWideLayout ? 300 : 190, height: usesWideLayout ? 450 : 285)
            .clipShape(.rect(cornerRadius: Theme.Radius.lg))
            .themeShadow(.md)
            .overlay(alignment: .bottomTrailing) { posterMenu(for: title) }
            .frame(maxWidth: .infinity, alignment: overviewAlignment)

        if let genreAndRuntime = viewModel.genreAndRuntime {
            Text(genreAndRuntime)
                .font(Theme.Fonts.body(16, relativeTo: .subheadline))
                .foregroundStyle(Theme.Colors.textMuted)
                .multilineTextAlignment(isTwoColumn ? .leading : .center)
                .frame(maxWidth: .infinity, alignment: overviewAlignment)
        }

        actions(for: title)
    }

    /// Change poster: take or pick a photo (like a special edition case), or go back to TMDB's poster or the letter.
    private func posterMenu(for title: OwnedTitle) -> some View {
        Menu {
            if SystemImagePicker.isCameraAvailable {
                Button("Take a photo", systemImage: "camera") { isTakingPosterPhoto = true }
            }
            Button("Choose a photo", systemImage: "photo") { isPickingPosterPhoto = true }
            if title.customPoster != nil {
                Button(
                    (title.posterPath ?? "").isEmpty ? "Use the letter" : "Use the TMDB poster",
                    systemImage: "arrow.uturn.backward"
                ) {
                    viewModel.appModel.setCustomPoster(nil, on: title)
                }
            }
        } label: {
            Image(systemName: "photo.badge.plus")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.Colors.onAction)
                .frame(width: 36, height: 36)
                .background(Theme.Colors.action, in: .circle)
                .padding(8)
        }
        .accessibilityLabel("Change poster")
        .photosPicker(isPresented: $isPickingPosterPhoto, selection: $posterPhoto, matching: .images)
        .fullScreenCover(isPresented: $isTakingPosterPhoto) {
            SystemImagePicker(source: .camera) { data in
                isTakingPosterPhoto = false
                if let data, let prepared = PosterPhoto.prepared(from: data) {
                    viewModel.appModel.setCustomPoster(prepared, on: title)
                }
            }
            .ignoresSafeArea()
        }
        .task {
            // A new season of a show turns up here.
            await viewModel.refreshSeasons()
        }
        .task(id: posterPhoto) {
            guard let posterPhoto, let data = try? await posterPhoto.loadTransferable(type: Data.self),
                let prepared = PosterPhoto.prepared(from: data)
            else { return }
            viewModel.appModel.setCustomPoster(prepared, on: title)
            self.posterPhoto = nil
        }
    }

    /// Loan out (or Mark returned) and Add to list side by side, with Watch trailer centered below.
    private func actions(for title: OwnedTitle) -> some View {
        VStack(alignment: isTwoColumn ? .leading : .center, spacing: 10) {
            if !title.isOnShelf {
                Text("Not on your shelf")
                    .font(Theme.Fonts.body(14, weight: .semibold, relativeTo: .subheadline))
                    .foregroundStyle(Theme.Colors.textMuted)
                    .accessibilityIdentifier("detail.offShelf")
            }
            HStack(spacing: 10) {
                if !title.isOnShelf {
                    addToShelfMenu
                } else if !title.hasSeveralCopies, title.format.isPhysical {
                    // With several copies, each copy's row has its own Loan out.
                    if title.isLoanedOut {
                        Button {
                            viewModel.markReturned()
                        } label: {
                            Label("Mark returned", systemImage: "arrow.uturn.backward")
                        }
                        .buttonStyle(.pill(.primary, typeface: .body, fontSize: 15, height: 42, fullWidth: false))
                    } else {
                        Button {
                            viewModel.startMoving(loaning: true)
                        } label: {
                            Label("Loan out", systemImage: "person.badge.plus")
                        }
                        .buttonStyle(.pill(.primary, typeface: .body, fontSize: 15, height: 42, fullWidth: false))
                        .accessibilityHint("Choose who's borrowing it")
                    }
                }
                // Shows the lists it's already on, e.g. "Want to watch, Watched".
                AddToListMenu(item: .title(title)) {
                    PillMenuLabel(
                        text: viewModel.listNames ?? "Add to list",
                        systemImage: viewModel.listNames == nil ? "list.bullet.rectangle" : "checkmark"
                    )
                    .lineLimit(1)
                }
                .accessibilityLabel(viewModel.listNames.map { "On lists: \($0)" } ?? "Add to list")
                .accessibilityIdentifier("detail.addToList")
            }
            if let trailerURL = title.trailerURL {
                Link(destination: trailerURL) {
                    Label("Watch trailer", systemImage: "play.rectangle.fill")
                }
                .buttonStyle(.pill(.secondary, typeface: .body, fontSize: 15, height: 42, fullWidth: false))
                .accessibilityHint("Opens YouTube")
            }
        }
        .frame(maxWidth: .infinity, alignment: overviewAlignment)
    }

    /// "Add to shelf": pick how you have it. Its watches and review stay.
    private var addToShelfMenu: some View {
        Menu {
            ForEach(MediaFormat.allCases) { format in
                Button(format.label) { viewModel.addToShelf(as: format) }
            }
        } label: {
            PillMenuLabel(text: "Add to shelf", systemImage: "plus")
        }
        .accessibilityHint("Choose how you have it")
        .accessibilityIdentifier("detail.addToShelf")
    }

    /// iPad's right column: the title as a heading, the people box, "Own it instead", and Pick another.
    @ViewBuilder
    private func activity(for title: OwnedTitle) -> some View {
        if usesWideLayout {
            VStack(alignment: .leading, spacing: 6) {
                Text(title.title)
                    .font(Theme.Fonts.heading(40, relativeTo: .largeTitle))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let year = title.year {
                    Text(String(year))
                        .font(Theme.Fonts.body(17, relativeTo: .body))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
            }
            .padding(.bottom, 6)
        }
        people(for: title)
        ownItAndPickAnother(for: title)
    }

    @ViewBuilder
    private func ownItAndPickAnother(for title: OwnedTitle) -> some View {
        if viewModel.showsOwnItInstead {
            OwnItInsteadCard(title: title, state: viewModel.ownItState) {
                viewModel.startEditing()
            }
            // Looks again if the title's format, service, or catalog match changes.
            .task(id: "\(title.format.rawValue)-\(title.catalogID ?? 0)") {
                await viewModel.loadOwnItInstead()
            }
        }

        if viewModel.fromTonight {
            Button("Pick another") { pickAnother() }
                .buttonStyle(.pill(.primary, fontSize: 15, height: 50))
                .disabled(tonight.matches.count < 2)
        }
    }

    // MARK: - People

    /// One box for everyone: the user first, then each family member, each
    /// with a watched check, their stars, and "Log another watch" once watched.
    private func people(for title: OwnedTitle) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if let summary = viewModel.familySummary {
                Text(summary)
                    .font(Theme.Fonts.body(14, weight: .semibold, relativeTo: .subheadline))
                    .foregroundStyle(Theme.Colors.textMuted)
                    .accessibilityIdentifier("detail.familySummary")
            }

            yourRow(for: title)

            ForEach(viewModel.familyRows) { row in
                Divider()
                personRow(
                    avatar: FamilyAvatar(member: row.member, size: Self.avatarSize),
                    name: row.member.name,
                    detail: row.detail,
                    isChecked: row.hasSeen,
                    onToggle: { viewModel.setSeen(!row.hasSeen, by: row.member) },
                    rating: Binding(get: { row.rating ?? 0 }, set: { viewModel.setFamilyRating($0, by: row.member) }),
                    hasRating: row.rating != nil,
                    onClearRating: { viewModel.setFamilyRating(nil, by: row.member) },
                    onLogAnother: { viewModel.startLoggingWatch(for: row.member) }
                )
            }
        }
        .cardStyle(background: Theme.Colors.surface, bordered: true)
        .animation(.snappy(duration: 0.25), value: title.isReviewed)
        .confirmationDialog(
            "Remove all \(title.watchCount) of your watches of \(title.title)?",
            isPresented: $viewModel.isConfirmingWatchClear,
            titleVisibility: .visible
        ) {
            Button("Remove watch history", role: .destructive) { viewModel.confirmWatchClear() }
        } message: {
            Text("To remove just one watch, tap it in your watch history.")
        }
        .confirmationDialog(
            "Remove your review of \(title.title)?",
            isPresented: $viewModel.isConfirmingReviewRemoval,
            titleVisibility: .visible
        ) {
            Button("Remove review", role: .destructive) { viewModel.confirmReviewRemoval() }
        } message: {
            Text("What you wrote will be deleted.")
        }
        .confirmationDialog(
            "Mark \(viewModel.confirmingUnseen?.name ?? "them") as not seen?",
            isPresented: Binding(
                get: { viewModel.confirmingUnseen != nil },
                set: { if !$0 { viewModel.confirmingUnseen = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Not seen", role: .destructive) { viewModel.confirmUnseen() }
        } message: {
            Text(viewModel.unseenMessage)
        }
    }

    private static let avatarSize: CGFloat = 36

    /// The user's row, with their watch history and review note underneath.
    @ViewBuilder
    private func yourRow(for title: OwnedTitle) -> some View {
        let profile = viewModel.appModel.profile ?? .guest
        personRow(
            avatar: ProfileAvatar(name: viewModel.yourName, photoData: profile.photoData, photoAssetName: profile.photoAssetName, size: Self.avatarSize - 4),
            name: viewModel.yourName,
            detail: viewModel.watchedLabel,
            isChecked: viewModel.isWatched,
            onToggle: { viewModel.setWatched(!viewModel.isWatched) },
            rating: Binding(get: { viewModel.rating }, set: viewModel.setRating),
            hasRating: viewModel.isReviewed,
            onClearRating: { viewModel.setReviewed(false) },
            onLogAnother: { viewModel.startLoggingWatch() },
            identifierPrefix: "detail"
        )
        let chips = viewModel.seasonChips
        if !chips.isEmpty {
            SeasonGrid(
                chips: chips,
                progress: viewModel.seasonProgress,
                nextSeasonText: viewModel.nextSeasonText,
                onLog: viewModel.logSeason,
                onDate: viewModel.dateSeason,
                onClear: viewModel.clearSeason
            )
            .padding(.leading, Self.avatarSize + 10)
        }
        watchHistory(for: title)
        if let review = title.review {
            VStack(alignment: .leading, spacing: 8) {
                if !review.text.isEmpty {
                    Text(review.text)
                        .font(Theme.Fonts.body(15, relativeTo: .subheadline))
                        .lineSpacing(3)
                        .lineLimit(3)
                }
                FlowLayout(spacing: 16) {
                    Button(review.text.isEmpty ? "Add a note" : "Edit note") {
                        viewModel.isWritingNote = true
                    }
                    Button("See all reviews") {
                        router.push(.reviews(highlighting: title.persistentModelID))
                    }
                }
                .font(Theme.Fonts.body(15, weight: .semibold))
                .foregroundStyle(Theme.Colors.link)
            }
            .padding(.leading, Self.avatarSize + 10)
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    /// Avatar and name, a watched check, and stars, with "Log another watch" under
    /// the avatar once they've watched it.
    private func personRow(
        avatar: some View, name: String, detail: String, isChecked: Bool, onToggle: @escaping () -> Void,
        rating: Binding<Double>, hasRating: Bool, onClearRating: @escaping () -> Void,
        onLogAnother: @escaping () -> Void, identifierPrefix: String? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 10) {
                avatar
                    .frame(width: Self.avatarSize, height: Self.avatarSize)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(Theme.Fonts.body(16, weight: .semibold))
                    Text(detail)
                        .font(Theme.Fonts.body(13, relativeTo: .footnote))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 4)
                Button(action: onToggle) {
                    Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(isChecked ? Theme.Colors.action : Theme.Colors.textMuted)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Watched")
                .accessibilityValue(isChecked ? "Yes" : "No")
                .accessibilityHint("\(name)")
                .accessibilityAddTraits(.isToggle)
                .accessibilityIdentifier(identifierPrefix.map { "\($0).watched" } ?? "family.watched.\(name)")
                // Their own stars. Rating it also counts as watching it.
                HalfStarPicker(rating: rating, size: 18, spacing: 3, accessibilityName: "\(name)'s rating")
                    .accessibilityIdentifier(identifierPrefix.map { "\($0).rating" } ?? "family.rating.\(name)")
                    .contextMenu {
                        if hasRating {
                            Button("Clear \(name)'s rating", systemImage: "xmark", action: onClearRating)
                        }
                    }
            }
            if isChecked {
                Button(action: onLogAnother) {
                    Label("Log another watch", systemImage: "plus.circle")
                }
                .font(Theme.Fonts.body(14, weight: .semibold))
                .foregroundStyle(Theme.Colors.link)
                .padding(.leading, Self.avatarSize + 10)
                .frame(minHeight: 32)
                .accessibilityLabel("Log another watch for \(name)")
            }
        }
    }

    // MARK: - Watch history, tags, and location

    /// The user's watches: "3rd watch · Oct 21, 2026" rows, newest first. Tap
    /// one to edit or delete it. The newest few show until "See all".
    @ViewBuilder
    private func watchHistory(for title: OwnedTitle) -> some View {
        let rows = viewModel.watchRows
        if !rows.isEmpty {
            let visibleRows = showsAllWatches ? rows : Array(rows.prefix(Self.collapsedWatchCount))
            VStack(alignment: .leading, spacing: 2) {
                ForEach(visibleRows) { row in
                    Button {
                        viewModel.startEditing(row.watch)
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: "calendar")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Theme.Colors.textMuted)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(row.label) · \(row.watch.dateText)")
                                    .font(Theme.Fonts.body(15, weight: .semibold))
                                if let viewers = TitleDetailViewModel.viewersText(for: row.watch) {
                                    Text(viewers)
                                        .font(Theme.Fonts.body(13, relativeTo: .footnote))
                                        .foregroundStyle(Theme.Colors.textMuted)
                                }
                                if !row.watch.note.isEmpty {
                                    Text(row.watch.note)
                                        .font(Theme.Fonts.body(13, relativeTo: .footnote))
                                        .foregroundStyle(Theme.Colors.textMuted)
                                }
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Theme.Colors.textMuted)
                                .accessibilityHidden(true)
                        }
                        .frame(minHeight: 40)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Edit or delete this watch")
                }
                if rows.count > Self.collapsedWatchCount {
                    Button(showsAllWatches ? "Show fewer" : "See all \(rows.count) watches") {
                        withAnimation(.snappy) { showsAllWatches.toggle() }
                    }
                    .font(Theme.Fonts.body(14, weight: .semibold))
                    .foregroundStyle(Theme.Colors.link)
                    .frame(minHeight: 36)
                }
            }
            .padding(.leading, Self.avatarSize + 10)
        }
    }

    /// The title's tags, with a button to change them.
    private func tags(for title: OwnedTitle) -> some View {
        FlowLayout(spacing: 6) {
            Text("Tags:")
                .font(Theme.Fonts.body(16, weight: .bold))
            ForEach(title.sortedTags) { tag in
                UserTagChip(tag: tag)
            }
            Button(title.tags.isEmpty ? "Add tag" : "Edit") { viewModel.isPickingTags = true }
                .buttonStyle(.pill(.secondary, typeface: .body, fontSize: 14, height: 32, fullWidth: false))
                .accessibilityLabel(title.tags.isEmpty ? "Add tag" : "Edit tags")
        }
    }

    /// Every copy the user has (the DVD, the digital copy that came with it),
    /// with where each is and whether it's loaned out. Tap one to change it.
    @ViewBuilder
    private func place(for title: OwnedTitle) -> some View {
        if title.isOnShelf {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(title.hasSeveralCopies ? "Copies (\(title.copyCount))" : "Your copy")
                        .font(Theme.Fonts.body(16, weight: .bold))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("Add a copy") { viewModel.startAddingCopy() }
                        .font(Theme.Fonts.body(15, weight: .semibold))
                        .foregroundStyle(Theme.Colors.link)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("detail.addCopy")
                }
                if title.isShow, let seasons = title.ownedSeasonsSummary {
                    Text("Owns \(seasons)\(title.seasonCount.map { " of \($0)" } ?? "")")
                        .font(Theme.Fonts.body(14, relativeTo: .subheadline))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
                ForEach(viewModel.copies) { ref in
                    copyRow(ref.copy, of: title)
                }
            }
            .confirmationDialog(
                "Remove \(title.title) from your shelf?",
                isPresented: $viewModel.isConfirmingLastCopyRemoval,
                titleVisibility: .visible
            ) {
                if viewModel.appModel.hasHistory(title) {
                    Button("Keep in My History") { viewModel.removeLastCopy(keepingHistory: true) }
                }
                Button("Delete Everything", role: .destructive) { viewModel.removeLastCopy(keepingHistory: false) }
            } message: {
                Text(viewModel.appModel.hasHistory(title)
                    ? "It's your only copy. Keep its watches and review in your history, or delete it all."
                    : "It's your only copy.")
            }
        }
    }

    private func copyRow(_ copy: any CopyDetails, of title: OwnedTitle) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Button {
                viewModel.startEditing(copy: copy)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: copy.formatSystemImage)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Theme.Colors.action)
                        .frame(width: 28)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(copy.copyName)
                            .font(Theme.Fonts.body(16, weight: .semibold))
                        let detail = TitleDetailViewModel.copyDetail(for: copy, of: title)
                        if !detail.isEmpty {
                            Text(detail)
                                .font(Theme.Fonts.body(13, relativeTo: .footnote))
                                .foregroundStyle(copy.isLoanedOut ? Theme.Colors.text : Theme.Colors.textMuted)
                        }
                        if let due = TitleDetailViewModel.dueText(for: copy) {
                            TagView(text: due, style: copy.isLoanOverdue ? .main : .neutral, systemImage: "bell")
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Change this copy")

            Menu {
                Button("Edit", systemImage: "pencil") { viewModel.startEditing(copy: copy) }
                if copy.format.isPhysical {
                    if copy.isLoanedOut {
                        Button("Mark returned", systemImage: "arrow.uturn.backward") { viewModel.markReturned(copy) }
                    } else {
                        Button("Loan out", systemImage: "person.badge.plus") { viewModel.startMoving(copy, loaning: true) }
                        Button("Move", systemImage: "mappin") { viewModel.startMoving(copy) }
                    }
                }
                Button("Remove this copy", systemImage: "trash", role: .destructive) { viewModel.removeCopy(copy) }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 20))
                    .foregroundStyle(Theme.Colors.link)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("More for \(copy.copyName)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Theme.Colors.surface, in: .rect(cornerRadius: Theme.Radius.md))
        .accessibilityElement(children: .contain)
    }

    /// The user's own notes about this title, like "Signed copy". Separate from the review.
    private func notes(for title: OwnedTitle) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Notes")
                    .font(Theme.Fonts.body(16, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button(title.notes.isEmpty ? "Add a note" : "Edit") { viewModel.isEditingNotes = true }
                    .font(Theme.Fonts.body(15, weight: .semibold))
                    .foregroundStyle(Theme.Colors.link)
                    .frame(minHeight: 44)
                    .accessibilityLabel(title.notes.isEmpty ? "Add a note about this title" : "Edit notes")
                    .accessibilityIdentifier("detail.notes")
            }
            if !title.notes.isEmpty {
                Text(title.notes)
                    .font(Theme.Fonts.body(16, relativeTo: .body))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(Theme.Colors.text)
    }

    // MARK: - Overview and details

    /// The synopsis, then the movie's details in a readable two-column list.
    private func about(for title: OwnedTitle) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            if !title.overview.trimmed.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Overview")
                        .font(Theme.Fonts.heading(21, relativeTo: .title3))
                        .accessibilityAddTraits(.isHeader)
                    Text(title.overview)
                        .font(Theme.Fonts.body(17, relativeTo: .body))
                        .lineSpacing(5)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 14) {
                Text("Details")
                    .font(Theme.Fonts.heading(21, relativeTo: .title3))
                    .accessibilityAddTraits(.isHeader)
                let rows =
                    viewModel.infoRows.map { ($0.label, $0.value) }
                    + viewModel.appModel.customFieldRows(for: title).map { ($0.name, $0.value) }
                Grid(alignment: .topLeading, horizontalSpacing: 16, verticalSpacing: 12) {
                    ForEach(rows, id: \.0) { label, value in
                        GridRow {
                            Text(label)
                                .font(Theme.Fonts.body(16, weight: .bold))
                                .gridColumnAlignment(.leading)
                            Text(value)
                                .font(Theme.Fonts.body(17, relativeTo: .body))
                                .lineSpacing(3)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(label): \(value)")
                    }
                }
                if let url = title.imdbURL {
                    Link(destination: url) {
                        Label("See it on IMDb", systemImage: "arrow.up.right.square")
                    }
                    .font(Theme.Fonts.body(16, weight: .bold))
                    .foregroundStyle(Theme.Colors.link)
                    .frame(minHeight: 44)
                }
            }
            .cardStyle(bordered: true)
        }
        .foregroundStyle(Theme.Colors.text)
    }

    // MARK: - Actions

    /// Swaps this screen for another random Tonight match.
    private func pickAnother() {
        guard let next = tonight.pick(excluding: viewModel.titleID) else { return }
        router.replaceTop(with: .titleDetail(next, fromTonight: true))
    }
}

#Preview("Detail with family") {
    @Previewable @State var appModel = AppViewModel.preview(withFamily: true)
    NavigationStack {
        if let title = appModel.titles.first(where: { $0.title == "The Lake House" }) {
            TitleDetailView(titleID: title.persistentModelID, fromTonight: false, appModel: appModel)
        }
    }
    .environment(appModel)
    .environment(AppRouter())
    .environment(TonightViewModel(appModel: appModel))
    .task { await appModel.start() }
}
