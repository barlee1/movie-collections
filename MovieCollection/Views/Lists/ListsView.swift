//
//  ListsView.swift
//  MovieCollection
//
//  Purpose: The Lists tab: the automatic Watched and Reviewed lists, then
//  every list the user has made, like "Want to watch" or "Show Babe these
//  movies", with a count and its first posters. Make a new list, drag to
//  reorder, swipe to delete.
//  Used in: RootTabView (Lists tab).
//

import SwiftUI

struct ListsView: View {
    @Environment(AppViewModel.self) private var appModel
    @Environment(AppRouter.self) private var router
    @Environment(\.usesWideLayout) private var usesWideLayout
    @State private var isMakingList = false
    @State private var deleting: MovieList?

    var body: some View {
        List {
            Section {
                ScreenHeader(
                    title: "Your lists",
                    subtitle: "Movies to watch, to buy, or to show someone. Add anything, on your shelf or not.",
                    titleSize: 34
                )
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 8, leading: Theme.Spacing.page, bottom: 4, trailing: Theme.Spacing.page))

                Button {
                    isMakingList = true
                } label: {
                    Label("New list", systemImage: "plus")
                }
                .buttonStyle(.pill(.primary, typeface: .body, fontSize: 15, height: 44, fullWidth: false))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 4, leading: Theme.Spacing.page, bottom: 8, trailing: Theme.Spacing.page))
            }

            // Automatic lists first; they fill themselves and can't be edited.
            Section {
                ForEach(SmartList.allCases) { kind in
                    Button {
                        router.push(.smartList(kind))
                    } label: {
                        smartRow(for: kind)
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Theme.Colors.surface)
                    .accessibilityIdentifier("lists.smart.\(kind.rawValue)")
                }
            } footer: {
                Text("Automatic: everything you've watched or reviewed, on your shelf or not.")
                    .font(Theme.Fonts.body(13, relativeTo: .footnote))
            }

            if appModel.lists.isEmpty {
                Text("No lists yet. Tap New list to make one.")
                    .font(Theme.Fonts.body(15))
                    .foregroundStyle(Theme.Colors.textMuted)
                    .listRowBackground(Color.clear)
            }

            Section {
                ForEach(appModel.lists) { list in
                    Button {
                        router.push(.list(list.id))
                    } label: {
                        row(for: list)
                    }
                    .buttonStyle(.plain)
                    // Each list wears its own color.
                    .listRowBackground(TagPalette.colors(list.colorIndex).fill)
                    .swipeActions {
                        Button("Delete", role: .destructive) { deleting = list }
                    }
                }
                .onMove { source, destination in
                    var ordered = appModel.lists
                    ordered.move(fromOffsets: source, toOffset: destination)
                    appModel.reorderLists(ordered)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .contentMargins(.top, 4, for: .scrollContent)
        .frame(maxWidth: usesWideLayout ? Theme.Layout.wideWidth : Theme.Layout.readableWidth)
        .frame(maxWidth: .infinity)
        .themedScreen()
        .sheet(isPresented: $isMakingList) {
            ListEditorSheet(list: nil) { name, colorIndex in
                if let list = appModel.addList(named: name, emoji: nil, colorIndex: colorIndex) {
                    router.push(.list(list.id))
                }
            }
        }
        .confirmationDialog(
            "Delete \(deleting?.name ?? "this list")?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            titleVisibility: .visible,
            presenting: deleting
        ) { list in
            Button("Delete List", role: .destructive) { appModel.deleteList(list) }
        } message: { list in
            Text("The movies stay on your shelf. Only this list and its notes go.")
        }
    }

    private func smartRow(for kind: SmartList) -> some View {
        let count = kind.titles(in: appModel).count
        return HStack(spacing: 14) {
            Image(systemName: kind.systemImage)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Theme.Colors.action)
                .frame(width: 44, height: 44)
                .background(Theme.Colors.tintMain, in: .rect(cornerRadius: Theme.Radius.sm))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(kind.name)
                        .font(Theme.Fonts.heading(19, relativeTo: .headline))
                    Image(systemName: "sparkles")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.Colors.textMuted)
                        .accessibilityHidden(true)
                }
                Text("\(count) \(count == 1 ? "title" : "titles")")
                    .font(Theme.Fonts.body(15, relativeTo: .subheadline))
                    .foregroundStyle(Theme.Colors.textMuted)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.Colors.textMuted)
        }
        .padding(.vertical, 6)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(kind.name), automatic list, \(count) titles")
    }

    private func row(for list: MovieList) -> some View {
        let ink = TagPalette.colors(list.colorIndex).text
        return HStack(spacing: 14) {
            ListCollage(list: list, width: 60)
            VStack(alignment: .leading, spacing: 4) {
                Text(list.displayName)
                    .font(Theme.Fonts.heading(19, relativeTo: .headline))
                Text("\(list.entries.count) \(list.entries.count == 1 ? "movie" : "movies")")
                    .font(Theme.Fonts.body(15, relativeTo: .subheadline))
            }
            .foregroundStyle(ink)
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(ink)
        }
        .padding(.vertical, 6)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(list.name), \(list.entries.count) movies")
    }
}

#Preview {
    let appModel = AppViewModel.preview()
    NavigationStack {
        ListsView()
    }
    .environment(appModel)
    .environment(AppRouter())
    .task { await appModel.start() }
}
