//
//  SeasonGrid.swift
//  MovieCollection
//
//  Purpose: A TV show's seasons on its detail screen: a progress bar
//  ("Watched 3 of 15"), then one chip per season, filled once watched, with
//  a count for rewatches and a small mark on seasons the user owns. Tapping a
//  season logs it as watched (date unknown); its menu adds a date, logs a
//  rewatch, or removes its watches.
//  Used in: TitleDetailView.
//

import SwiftUI

struct SeasonGrid: View {
    let chips: [TitleDetailViewModel.SeasonChip]
    let progress: (watched: Int, total: Int)?
    let nextSeasonText: String?
    let onLog: (Int) -> Void
    let onDate: (Int) -> Void
    let onClear: (Int) -> Void

    private let columns = [GridItem(.adaptive(minimum: 64), spacing: 8)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let progress {
                WatchProgressBar(watched: progress.watched, total: progress.total, noun: "seasons")
            }
            if let nextSeasonText {
                Text(nextSeasonText)
                    .font(Theme.Fonts.body(14, relativeTo: .subheadline))
                    .foregroundStyle(Theme.Colors.textMuted)
            }
            LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                ForEach(chips) { chip in
                    chipButton(chip)
                }
            }
            Text("Tap a season to mark it watched. Press and hold to add a date or remove it.")
                .font(Theme.Fonts.body(12, relativeTo: .caption))
                .foregroundStyle(Theme.Colors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("detail.seasons")
    }

    private func chipButton(_ chip: TitleDetailViewModel.SeasonChip) -> some View {
        Button {
            // A watched season's tap does nothing harmful: its menu has the rest.
            if !chip.isWatched { onLog(chip.number) }
        } label: {
            VStack(spacing: 2) {
                HStack(spacing: 3) {
                    if chip.isWatched {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                    }
                    Text("S\(chip.number)")
                        .font(Theme.Fonts.body(15, weight: .semibold))
                }
                Text(caption(for: chip))
                    .font(Theme.Fonts.body(11, relativeTo: .caption2))
                    .opacity(0.85)
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(chip.isWatched ? Theme.Colors.onAction : Theme.Colors.text)
            .background(
                chip.isWatched ? Theme.Colors.action : Theme.Colors.surface,
                in: .rect(cornerRadius: Theme.Radius.sm)
            )
            .overlay {
                RoundedRectangle(cornerRadius: Theme.Radius.sm)
                    .strokeBorder(chip.isWatched ? Color.clear : Theme.Colors.divider)
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(chip.isWatched ? "Watched again" : "Mark watched", systemImage: "checkmark.circle") {
                onLog(chip.number)
            }
            Button("When did you watch it?", systemImage: "calendar") { onDate(chip.number) }
            if chip.watchCount > 0 {
                Button("Remove watches", systemImage: "trash", role: .destructive) { onClear(chip.number) }
            }
        }
        .accessibilityLabel(accessibilityText(for: chip))
        .accessibilityHint(chip.isWatched ? "" : "Marks it watched")
        .accessibilityIdentifier("season.\(chip.number)")
    }

    /// "2×", "Owned", "Owned · 2×", or blank.
    private func caption(for chip: TitleDetailViewModel.SeasonChip) -> String {
        var parts: [String] = []
        if chip.isOwned { parts.append("Owned") }
        if chip.watchCount > 1 { parts.append("\(chip.watchCount)×") }
        return parts.isEmpty ? " " : parts.joined(separator: " · ")
    }

    private func accessibilityText(for chip: TitleDetailViewModel.SeasonChip) -> String {
        var parts = ["Season \(chip.number)"]
        if chip.isWatched {
            parts.append(chip.watchCount > 1 ? "watched \(chip.watchCount) times" : "watched")
        } else {
            parts.append("not watched")
        }
        if chip.isOwned { parts.append("owned") }
        return parts.joined(separator: ", ")
    }
}

#Preview {
    SeasonGrid(
        chips: (1...7).map {
            .init(number: $0, watchCount: $0 < 4 ? ($0 == 2 ? 2 : 1) : 0, isCoveredByShow: false, isOwned: $0 <= 5)
        },
        progress: (3, 7),
        nextSeasonText: "Pick up with Season 4",
        onLog: { _ in }, onDate: { _ in }, onClear: { _ in }
    )
    .padding()
    .background(Theme.Colors.background)
}
