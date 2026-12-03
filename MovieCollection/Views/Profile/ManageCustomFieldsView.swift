//
//  ManageCustomFieldsView.swift
//  MovieCollection
//
//  Purpose: Settings › Custom fields: things the user tracks across every
//  title, like "Region", "Steelbook", or "Bought from". Add a field, tap one
//  to rename it or change its type and choices, drag to reorder, swipe to delete.
//  Used in: RootTabView (Route.manageCustomFields), opened from Settings.
//

import SwiftUI

struct ManageCustomFieldsView: View {
    @Environment(AppViewModel.self) private var appModel
    @State private var editing: CustomField?
    @State private var isAdding = false
    @State private var deleting: CustomField?

    var body: some View {
        List {
            Section {
                Button {
                    isAdding = true
                } label: {
                    Label("Add a field", systemImage: "plus.circle.fill")
                        .font(Theme.Fonts.body(16, weight: .semibold))
                }
                .accessibilityIdentifier("customFields.add")
            } footer: {
                Text("Fields show on every title's detail screen once filled in, and can be edited in Edit. They're columns in spreadsheet import and export, and stay on this phone.")
            }

            Section {
                if appModel.customFields.isEmpty {
                    Text("No custom fields yet. Try \"Region\", \"Steelbook\", or \"Bought from\".")
                        .font(Theme.Fonts.body(15))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
                ForEach(appModel.customFields) { field in
                    Button {
                        editing = field
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: field.kind.systemImage)
                                .frame(width: 24)
                                .foregroundStyle(Theme.Colors.action)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(field.name)
                                    .font(Theme.Fonts.body(16, weight: .semibold))
                                Text(summary(for: field))
                                    .font(Theme.Fonts.body(13, relativeTo: .footnote))
                                    .foregroundStyle(Theme.Colors.textMuted)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Theme.Colors.textMuted)
                                .accessibilityHidden(true)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .swipeActions {
                        Button("Delete", role: .destructive) { deleting = field }
                    }
                }
                .onMove { source, destination in
                    var ordered = appModel.customFields
                    ordered.move(fromOffsets: source, toOffset: destination)
                    appModel.reorderCustomFields(ordered)
                }
            }
        }
        .readableWidth()
        .scrollContentBackground(.hidden)
        .background(Theme.Colors.background.ignoresSafeArea())
        .foregroundStyle(Theme.Colors.text)
        .tint(Theme.Colors.action)
        .navigationTitle("Custom fields")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isAdding) {
            CustomFieldEditor(field: nil)
        }
        .sheet(item: $editing) { field in
            CustomFieldEditor(field: field)
        }
        .confirmationDialog(
            "Delete \(deleting?.name ?? "this field")?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            titleVisibility: .visible,
            presenting: deleting
        ) { field in
            Button("Delete Field", role: .destructive) { appModel.deleteCustomField(field) }
        } message: { field in
            let count = field.values.count
            Text(count == 0 ? "No titles have a value for it yet." : "\(count) \(count == 1 ? "title loses its" : "titles lose their") \(field.name).")
        }
    }

    /// e.g. "Choice · A, B, Free · 12 titles"
    private func summary(for field: CustomField) -> String {
        var parts = [field.kind.rawValue]
        if field.kind == .choice, !field.options.isEmpty { parts.append(field.options.joined(separator: ", ")) }
        let count = field.values.count
        parts.append("\(count) \(count == 1 ? "title" : "titles")")
        return parts.joined(separator: " · ")
    }
}

/// Add a field, or rename one and change its type and choices.
private struct CustomFieldEditor: View {
    let field: CustomField?
    @Environment(AppViewModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var kind: CustomFieldKind
    @State private var options: [String]
    @State private var newOption = ""

    init(field: CustomField?) {
        self.field = field
        _name = State(initialValue: field?.name ?? "")
        _kind = State(initialValue: field?.kind ?? .text)
        _options = State(initialValue: field?.options ?? [])
    }

    private var nameIsTaken: Bool {
        appModel.customFields.contains { $0 !== field && $0.name.lowercased() == name.trimmed.lowercased() }
    }

    private var canSave: Bool {
        !name.trimmed.isEmpty && !nameIsTaken && (kind != .choice || !options.isEmpty)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("e.g. Region", text: $name)
                        .accessibilityIdentifier("customField.name")
                    if nameIsTaken {
                        Text("You already have a field with that name.")
                            .font(Theme.Fonts.body(13, relativeTo: .footnote))
                            .foregroundStyle(Theme.Colors.error)
                    }
                }
                Section {
                    Picker("Type", selection: $kind) {
                        ForEach(CustomFieldKind.allCases) { kind in
                            Label(kind.rawValue, systemImage: kind.systemImage).tag(kind)
                        }
                    }
                } header: {
                    Text("Type")
                } footer: {
                    if let field, field.kind != kind, !field.values.isEmpty {
                        Text("Values that fit the new type are kept, like text that matches a choice. Others are cleared.")
                    } else {
                        Text(kind.example)
                    }
                }
                if kind == .choice {
                    Section("Choices") {
                        ForEach(options, id: \.self) { option in
                            Text(option)
                        }
                        .onDelete { options.remove(atOffsets: $0) }
                        .onMove { options.move(fromOffsets: $0, toOffset: $1) }
                        HStack {
                            TextField("Add a choice", text: $newOption)
                                .submitLabel(.done)
                                .onSubmit(addOption)
                            Button("Add", action: addOption)
                                .disabled(newOption.trimmed.isEmpty)
                        }
                    }
                }
            }
            .font(Theme.Fonts.body(16))
            .scrollContentBackground(.hidden)
            .background(Theme.Colors.background.ignoresSafeArea())
            .navigationTitle(field == nil ? "New field" : "Edit field")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(!canSave)
                }
            }
        }
        .tint(Theme.Colors.action)
    }

    private func addOption() {
        let option = newOption.trimmed
        guard !option.isEmpty, !options.contains(where: { $0.lowercased() == option.lowercased() }) else { return }
        options.append(option)
        newOption = ""
    }

    private func save() {
        if let field {
            appModel.updateCustomField(field, name: name, kind: kind, options: options)
        } else {
            appModel.addCustomField(named: name, kind: kind, options: options)
        }
        dismiss()
    }
}

#Preview {
    let appModel = AppViewModel.preview()
    NavigationStack {
        ManageCustomFieldsView()
    }
    .environment(appModel)
    .task {
        await appModel.start()
        appModel.addCustomField(named: "Region", kind: .choice, options: ["A", "B", "Free"])
        appModel.addCustomField(named: "Steelbook", kind: .yesNo)
    }
}
