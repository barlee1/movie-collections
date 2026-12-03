//
//  navBar.swift
//  MovieCollection
//
//  Created by Kylee Brown on 9/24/26.
//
//
//  Purpose: The app's bottom tab bar: five icon-and-label buttons on the
//  nav bar color, with a highlight-colored pill behind the active tab.
//  Used in: RootTabView
//

import SwiftUI

struct navBar: View {
    let selectedTab: AppTab
    let onSelect: (AppTab) -> Void

    /// Compact height means landscape on iPhone, where the bar gets much shorter.
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var isCompact: Bool { verticalSizeClass == .compact }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                tabButton(for: tab)
                    .frame(maxWidth: .infinity)
            }
        }
        // On iPad the buttons stay grouped in the middle instead of spreading edge to edge.
        .frame(maxWidth: Theme.Layout.barWidth)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 6)
        .padding(.top, isCompact ? 4 : 8)
        .padding(.bottom, isCompact ? 0 : 4)
        .background(Theme.Colors.navBar.ignoresSafeArea(edges: .bottom))
        // Keep the bar a fixed shape at the largest accessibility text sizes.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func tabButton(for tab: AppTab) -> some View {
        let isSelected = tab == selectedTab
        return Button {
            onSelect(tab)
        } label: {
            // Portrait stacks the icon over the label; landscape puts them side by side.
            let layout =
                isCompact
                ? AnyLayout(HStackLayout(spacing: 6))
                : AnyLayout(VStackLayout(spacing: 4))
            layout {
                Image(systemName: tab.systemImage)
                    .font(.system(size: isCompact ? 17 : 20, weight: .bold))
                    .frame(height: isCompact ? 20 : 24)
                Text(tab.label)
                    .font(Theme.Fonts.body(12, weight: .semibold, relativeTo: .caption))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? Theme.Colors.navBarActiveContent : Theme.Colors.navBarContent)
            .padding(.horizontal, isCompact ? 14 : 0)
            .frame(minWidth: 64, minHeight: isCompact ? 36 : 56)
            .background(isSelected ? Theme.Colors.navBarActive : .clear, in: .rect(cornerRadius: 18))
            .contentShape(.rect(cornerRadius: 18))
            // Switch the highlight instantly; animating it blends yellow into the bar's purple.
            .transaction { $0.animation = nil }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Previews

#Preview("Shelf selected") {
    VStack {
        Spacer()
        navBar(selectedTab: .shelf) { _ in }
    }
    .background(Theme.Colors.background)
}

#Preview("Profile selected") {
    VStack {
        Spacer()
        navBar(selectedTab: .profile) { _ in }
    }
    .background(Theme.Colors.background)
}

// MARK: - iPad sidebar

/// The iPad version of the tab bar: a sidebar down the left edge with the
/// app's name and a row per tab, in the same colors as the bottom bar.
/// Used by RootTabView when `usesWideLayout` is on.
struct SideBar: View {
    let selectedTab: AppTab
    let onSelect: (AppTab) -> Void

    static let width: CGFloat = 240

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(AppInfo.displayName)
                .font(Theme.Fonts.heading(30, relativeTo: .title))
                .foregroundStyle(Theme.Colors.navBarContent)
                .padding(.horizontal, 14)
                .padding(.top, 24)
                .padding(.bottom, 20)
                .accessibilityAddTraits(.isHeader)

            ForEach(AppTab.allCases) { tab in
                row(for: tab)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .frame(width: Self.width, alignment: .leading)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.Colors.navBar.ignoresSafeArea())
        // Rows keep their shape at the largest accessibility text sizes.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func row(for tab: AppTab) -> some View {
        let isSelected = tab == selectedTab
        return Button {
            onSelect(tab)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: tab.systemImage)
                    .font(.system(size: 22, weight: .bold))
                    .frame(width: 30)
                Text(tab.label)
                    .font(Theme.Fonts.body(18, weight: .semibold, relativeTo: .body))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(isSelected ? Theme.Colors.navBarActiveContent : Theme.Colors.navBarContent)
            .padding(.horizontal, 14)
            .frame(minHeight: 54)
            .background(isSelected ? Theme.Colors.navBarActive : .clear, in: .rect(cornerRadius: 18))
            .contentShape(.rect(cornerRadius: 18))
            // Switch the highlight instantly; animating it blends yellow into the bar's purple.
            .transaction { $0.animation = nil }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview("iPad sidebar") {
    HStack(spacing: 0) {
        SideBar(selectedTab: .tonight) { _ in }
        Theme.Colors.background
    }
}
