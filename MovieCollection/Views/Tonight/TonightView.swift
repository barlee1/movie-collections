//
//  TonightView.swift
//  MovieCollection
//
//  Purpose: The Tonight tab: narrow the shelf by who's watching, mood, genre,
//  runtime, format, watched state, and film rating, then pick one at random.
//  On iPad the filters sit beside a results panel showing every match.
//  Used in: RootTabView (Tonight tab).
//

import SwiftData
import SwiftUI

struct TonightView: View {
    @Environment(TonightViewModel.self) private var viewModel
    @Environment(AppRouter.self) private var router
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private var isLandscape: Bool { verticalSizeClass == .compact }
    /// Regular width (iPad, wide windows) has room to wrap every chip row,
    /// so none of them scroll sideways and get cut off at the column edge.
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.usesWideLayout) private var usesWideLayout

    var body: some View {
        if usesWideLayout {
            wideLayout
        } else {
            ScrollView {
                filters
                    .padding(.horizontal, Theme.Spacing.page)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                    .readableWidth()
            }
            .themedScreen()
            .safeAreaInset(edge: .bottom, spacing: 0) {
                pickBar
            }
        }
    }

    // MARK: - iPad

    /// Filters on the left, and on the right a panel with the pick button
    /// and every matching title, which updates as filters change.
    private var wideLayout: some View {
        HStack(alignment: .top, spacing: 36) {
            ScrollView {
                filters
                    .padding(.top, 24)
                    .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            TonightResultsPanel()
                // About 40% of the space, up to 420 pt, so the filters keep room in portrait.
                .containerRelativeFrame(.horizontal) { width, _ in min(420, width * 0.4) }
                .padding(.vertical, 24)
        }
        .padding(.horizontal, 36)
        .frame(maxWidth: Theme.Layout.wideWidth)
        .frame(maxWidth: .infinity)
        .themedScreen()
    }

    // MARK: - Filters

    private var filters: some View {
            VStack(alignment: .leading, spacing: 24) {
                ScreenHeader(title: "Tonight", subtitle: "Narrow your shelf down to what fits the mood.")

                if viewModel.appModel.titles.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Add a few movies to your shelf, and Tonight will pick one that fits the mood.")
                            .font(Theme.Fonts.body(15))
                        Button("Add movies") { router.select(.add) }
                            .buttonStyle(.pill(.primary, typeface: .body, fontSize: 15, height: 40, fullWidth: false))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardStyle(background: Theme.Colors.tintSecondary)
                    .accessibilityElement(children: .contain)
                }

                if viewModel.appModel.hasFamily {
                    whosWatching
                }

                group("Mood", scrolls: true) {
                    ForEach(Mood.allCases) { mood in
                        ChipButton(label: mood.rawValue, isOn: viewModel.moods.contains(mood)) {
                            viewModel.moods.toggle(mood)
                        }
                    }
                }

                group("Genre", scrolls: true) {
                    ForEach(viewModel.genreOptions, id: \.self) { genre in
                        ChipButton(label: genre, isOn: viewModel.genres.contains(genre)) {
                            viewModel.genres.toggle(genre)
                        }
                    }
                }

                if !viewModel.listOptions.isEmpty {
                    group("On a list", scrolls: true) {
                        ForEach(viewModel.listOptions) { list in
                            ChipButton(label: list.displayName, isOn: viewModel.listIDs.contains(list.id)) {
                                viewModel.listIDs.toggle(list.id)
                            }
                        }
                    }
                }

                if !viewModel.tagOptions.isEmpty {
                    group("Tags", scrolls: true) {
                        ForEach(viewModel.tagOptions) { tag in
                            ChipButton(label: tag.name, isOn: viewModel.tagIDs.contains(tag.id)) {
                                viewModel.tagIDs.toggle(tag.id)
                            }
                        }
                    }
                }

                group("Runtime") {
                    ForEach(TonightViewModel.RuntimeLimit.allCases) { limit in
                        ChipButton(label: limit.rawValue, isOn: viewModel.runtime == limit) {
                            viewModel.runtime = limit
                        }
                    }
                }

                group("Format") {
                    ChipButton(label: "Any", isOn: viewModel.format == nil) { viewModel.format = nil }
                    ForEach(MediaFormat.allCases) { format in
                        ChipButton(label: format.label, isOn: viewModel.format == format) {
                            viewModel.format = format
                        }
                    }
                }

                group("Seen it?") {
                    ForEach(TonightViewModel.SeenOption.allCases) { option in
                        ChipButton(label: option.rawValue, isOn: viewModel.seen == option) {
                            viewModel.seen = option
                        }
                    }
                }

                group("Your rating") {
                    ForEach(TonightViewModel.StarFilter.allCases) { option in
                        ChipButton(label: option.rawValue, isOn: viewModel.yourRating == option) {
                            viewModel.yourRating = option
                        }
                    }
                }

                if let note = viewModel.adjustmentNote {
                    Label(note, systemImage: "info.circle")
                        .font(Theme.Fonts.body(13, relativeTo: .footnote))
                        .foregroundStyle(Theme.Colors.textMuted)
                        .padding(.top, -12)
                        .transition(.opacity)
                }

                group("Film rating") {
                    ForEach(viewModel.ratingOptions) { rating in
                        ChipButton(label: rating.label, isOn: viewModel.ratings.contains(rating)) {
                            viewModel.ratings.toggle(rating)
                        }
                    }
                }
            }
    }

    // MARK: - Pieces

    /// Family members on the couch, how unseen a pick should be, and the
    /// film rating suggestion from the youngest one's age.
    private var whosWatching: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(text: "Who's watching?")
            FlowLayout(spacing: 8) {
                if let you = viewModel.appModel.familyYou {
                    FamilyMemberChip(you: you, isOn: viewModel.includesYou) {
                        viewModel.includesYou.toggle()
                    }
                }
                ForEach(viewModel.appModel.familyMembers) { member in
                    FamilyMemberChip(member: member, isOn: viewModel.viewerIDs.contains(member.id)) {
                        viewModel.viewerIDs.toggle(member.id)
                    }
                }
            }
            if viewModel.viewerCount > 1 {
                FlowLayout {
                    ForEach(TonightViewModel.ViewerMode.allCases) { mode in
                        ChipButton(label: mode.rawValue, isOn: viewModel.viewerMode == mode, size: .small) {
                            viewModel.viewerMode = mode
                        }
                    }
                }
            }
            if let label = viewModel.ageSuggestionLabel {
                ChipButton(label: label, isOn: viewModel.usesAgeSuggestion, size: .small) {
                    viewModel.usesAgeSuggestion.toggle()
                }
                .accessibilityHint("Shows only titles with these film ratings")
                if viewModel.usesAgeSuggestion {
                    Text("Titles without a film rating are left out. Tap to turn this off.")
                        .font(Theme.Fonts.body(13, relativeTo: .footnote))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
            }
        }
    }

    /// A labeled row of chips. Mood and Genre scroll sideways on iPhone; the rest
    /// (and everything on iPad) wrap.
    @ViewBuilder
    private func group<Chips: View>(_ title: String, scrolls: Bool = false, @ViewBuilder chips: () -> Chips) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(text: title)
            if scrolls, horizontalSizeClass != .regular {
                // In portrait the row runs to the screen edges, like the design. In
                // landscape it stays inside the page so it clears the rounded corners.
                let edgeBleed = isLandscape ? 0 : Theme.Spacing.page
                ScrollView(.horizontal) {
                    HStack(spacing: 8) { chips() }
                        .padding(.horizontal, edgeBleed)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -edgeBleed)
            } else {
                FlowLayout { chips() }
            }
        }
    }

    /// The sticky bottom bar with "Pick one for me" and the match count.
    private var pickBar: some View {
        // Portrait stacks the count under the button; landscape puts them on one
        // line to save height.
        let layout =
            isLandscape
            ? AnyLayout(HStackLayout(spacing: 16))
            : AnyLayout(VStackLayout(spacing: 8))
        return layout {
            Button("Pick one for me") {
                if let id = viewModel.pick() {
                    router.push(.titleDetail(id, fromTonight: true))
                }
            }
            .buttonStyle(.pill(.primary, typeface: .body, fontSize: 17, height: isLandscape ? 44 : 52))
            .disabled(viewModel.matches.isEmpty)

            Text(viewModel.matchLabel)
                .font(Theme.Fonts.body(13, relativeTo: .footnote))
                .foregroundStyle(Theme.Colors.textMuted)
                .contentTransition(.numericText())
                .animation(.snappy, value: viewModel.matches.count)
                .fixedSize()
        }
        // Centered and capped on wide screens, so the button isn't a full iPad wide.
        .frame(maxWidth: Theme.Layout.barWidth)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Theme.Spacing.page)
        .padding(.top, isLandscape ? 8 : 14)
        .padding(.bottom, isLandscape ? 8 : 16)
        .background(Theme.Colors.background)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.Colors.divider).frame(height: 1)
        }
    }
}

#Preview {
    let appModel = AppViewModel.preview(withFamily: true)
    NavigationStack {
        TonightView()
    }
    .environment(appModel)
    .environment(TonightViewModel(appModel: appModel))
    .environment(AppRouter())
    .task { await appModel.start() }
}

/// The iPad results panel: the match count, "Pick one for me", and every
/// matching title as a poster you can open.
private struct TonightResultsPanel: View {
    @Environment(TonightViewModel.self) private var viewModel
    @Environment(AppRouter.self) private var router

    private let columns = [GridItem(.adaptive(minimum: 130), spacing: 14)]

    var body: some View {
        let matches = viewModel.matches.sorted {
            TitleDisplay.sortKey(for: $0.title).localizedStandardCompare(TitleDisplay.sortKey(for: $1.title)) == .orderedAscending
        }
        VStack(alignment: .leading, spacing: 16) {
            Text(viewModel.matchLabel)
                .font(Theme.Fonts.heading(24, relativeTo: .title2))
                .contentTransition(.numericText())
                .animation(.snappy, value: matches.count)
                .accessibilityAddTraits(.isHeader)

            Button("Pick one for me") {
                if let id = viewModel.pick() {
                    router.push(.titleDetail(id, fromTonight: true))
                }
            }
            .buttonStyle(.pill(.primary, typeface: .body, fontSize: 17, height: 54))
            .disabled(matches.isEmpty)

            if matches.isEmpty {
                Text("Try turning off a filter or two.")
                    .font(Theme.Fonts.body(15))
                    .foregroundStyle(Theme.Colors.textMuted)
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(matches) { title in
                            Button {
                                router.push(.titleDetail(title.persistentModelID))
                            } label: {
                                ShelfPosterCard(
                                    title: title.title,
                                    letter: title.posterLetter,
                                    meta: ShelfViewModel.meta(for: title),
                                    format: title.format,
                                    isWatched: title.isWatched,
                                    poster: .of(title),
                                    formatName: title.formatName,
                                    titleSize: 17
                                )
                            }
                            .buttonStyle(.pressableCard)
                        }
                    }
                    .padding(.bottom, 8)
                }
                .scrollIndicators(.hidden)
            }
        }
        .padding(20)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.Colors.surface, in: .rect(cornerRadius: Theme.Radius.lg))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.lg).strokeBorder(Theme.Colors.divider))
    }
}
