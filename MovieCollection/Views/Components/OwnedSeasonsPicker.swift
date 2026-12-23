//
//  OwnedSeasonsPicker.swift
//  MovieCollection
//
//  Purpose: Which seasons of a TV show the user owns: "Complete series" as a
//  single tap, then one chip per season. For a show TMDB doesn't know (or
//  hasn't been matched), "Add a season" grows the list by hand.
//  Used in: AddTitleView, EditTitleView.
//

import SwiftUI

struct OwnedSeasonsPicker: View {
    @Binding var selection: [Int]
    /// The show's seasons from TMDB, or empty if they aren't known.
    let allSeasons: [Int]

    /// Seasons added by hand when TMDB's list isn't known.
    @State private var extraCount = 0

    private var shownSeasons: [Int] {
        if !allSeasons.isEmpty { return Array(Set(allSeasons + selection)).sorted() }
        let highest = max(selection.max() ?? 0, 1) + extraCount
        return Array(1...highest)
    }

    private var isComplete: Bool {
        !allSeasons.isEmpty && Set(allSeasons).isSubset(of: selection)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FlowLayout {
                if !allSeasons.isEmpty {
                    ChipButton(label: "Complete series", isOn: isComplete, size: .small) {
                        selection = isComplete ? [] : allSeasons
                    }
                    .accessibilityIdentifier("ownedSeasons.complete")
                }
                ForEach(shownSeasons, id: \.self) { number in
                    ChipButton(label: "S\(number)", isOn: selection.contains(number), size: .small) {
                        toggle(number)
                    }
                    .accessibilityLabel("Season \(number)")
                    .accessibilityIdentifier("ownedSeasons.\(number)")
                }
                if allSeasons.isEmpty {
                    ChipButton(label: "Add a season", isOn: false, size: .small) {
                        extraCount += 1
                    }
                }
            }
            Text(OwnedTitle.seasonsLabel(selection, allSeasons: allSeasons) ?? "None picked. Leave it empty if you only stream it.")
                .font(Theme.Fonts.body(13, relativeTo: .footnote))
                .foregroundStyle(Theme.Colors.textMuted)
        }
    }

    private func toggle(_ number: Int) {
        if let index = selection.firstIndex(of: number) {
            selection.remove(at: index)
        } else {
            selection = (selection + [number]).sorted()
        }
    }
}

#Preview {
    @Previewable @State var picked = [1, 2, 3]
    OwnedSeasonsPicker(selection: $picked, allSeasons: Array(1...7))
        .padding()
}
