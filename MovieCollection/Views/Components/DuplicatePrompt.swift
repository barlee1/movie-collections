//
//  DuplicatePrompt.swift
//  MovieCollection
//
//  Purpose: "You already have Inception · DVD · Living room. Did you mean to
//  add it again?" with Add another copy, Open the one I have, and Cancel.
//  Shown whenever something the user already owns is about to be added.
//  Used in: AddTitleView, ScanBarcodeView.
//

import SwiftUI

extension View {
    /// Asks before adding a title the user already has.
    /// - Parameters:
    ///   - match: The title they already have; set it to show the prompt.
    ///   - copyName: What's being added, like "Blu-ray", for the button.
    func duplicatePrompt(
        _ match: Binding<DuplicateFinder.Match?>,
        copyName: String,
        onAddCopy: @escaping (OwnedTitle) -> Void,
        onOpen: @escaping (OwnedTitle) -> Void
    ) -> some View {
        modifier(DuplicatePromptModifier(match: match, copyName: copyName, onAddCopy: onAddCopy, onOpen: onOpen))
    }
}

private struct DuplicatePromptModifier: ViewModifier {
    @Binding var match: DuplicateFinder.Match?
    let copyName: String
    let onAddCopy: (OwnedTitle) -> Void
    let onOpen: (OwnedTitle) -> Void

    func body(content: Content) -> some View {
        content.confirmationDialog(
            match.map(DuplicateFinder.heading(for:)) ?? "",
            isPresented: Binding(get: { match != nil }, set: { if !$0 { match = nil } }),
            titleVisibility: .visible,
            presenting: match
        ) { match in
            Button("Add another copy (\(copyName))") { onAddCopy(match.title) }
                .accessibilityIdentifier("duplicate.addCopy")
            Button("Open the one I have") { onOpen(match.title) }
                .accessibilityIdentifier("duplicate.open")
            Button("Cancel", role: .cancel) {}
        } message: { match in
            Text("\(DuplicateFinder.detail(for: match.title)). Did you mean to add it again?")
        }
    }
}
