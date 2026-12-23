//
//  WatchDateSheet.swift
//  MovieCollection
//
//  Purpose: Saying when something was watched, as much as the user
//  remembers: Don't know, a year, a month and year, or the exact date.
//  `WatchDatePicker` is the control; `WatchDateSheet` is the small sheet that
//  follows a one-tap "Watched" (the watch is already saved with an unknown
//  date, so closing the sheet keeps it that way).
//  Used in: TitleDetailView (after checking Watched), WatchSheet.
//

import SwiftUI

/// The four choices, then a year wheel, month and year wheels, or a date picker.
struct WatchDatePicker: View {
    @Binding var precision: WatchDatePrecision
    @Binding var date: Date

    private let calendar = Calendar.current
    private var thisYear: Int { calendar.component(.year, from: .now) }
    /// Every year a watch could be in, newest first.
    private var years: [Int] { Array((1900...thisYear).reversed()) }

    private var year: Binding<Int> {
        Binding(
            get: { calendar.component(.year, from: date) },
            set: { date = Self.clamped(year: $0, month: calendar.component(.month, from: date), calendar: calendar) }
        )
    }

    private var month: Binding<Int> {
        Binding(
            get: { calendar.component(.month, from: date) },
            set: { date = Self.clamped(year: calendar.component(.year, from: date), month: $0, calendar: calendar) }
        )
    }

    /// The 1st of that month, or this month if that one hasn't happened yet.
    static func clamped(year: Int, month: Int, calendar: Calendar = .current) -> Date {
        let picked = calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? .now
        return min(picked, .now)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("When", selection: $precision) {
                ForEach(WatchDatePrecision.allCases) { choice in
                    Text(choice.shortLabel).tag(choice)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("watchDate.precision")

            switch precision {
            case .unknown:
                Text("It's saved as watched. You can add the date any time from the watch history.")
                    .font(Theme.Fonts.body(15))
                    .foregroundStyle(Theme.Colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            case .year:
                Picker("Year", selection: year) {
                    ForEach(years, id: \.self) { Text(String($0)).tag($0) }
                }
                .pickerStyle(.wheel)
                .frame(maxHeight: 150)
            case .month:
                HStack(spacing: 0) {
                    Picker("Month", selection: month) {
                        ForEach(1...12, id: \.self) { number in
                            Text(calendar.monthSymbols[number - 1]).tag(number)
                        }
                    }
                    .pickerStyle(.wheel)
                    Picker("Year", selection: year) {
                        ForEach(years, id: \.self) { Text(String($0)).tag($0) }
                    }
                    .pickerStyle(.wheel)
                }
                .frame(maxHeight: 150)
            case .day:
                HStack(alignment: .center, spacing: 12) {
                    // Watches can't be in the future.
                    DateRow(label: "Watched on", selection: $date, latest: .now)
                    Button("Today") { date = .now }
                        .buttonStyle(.pill(.secondary, typeface: .body, fontSize: 15, height: 38, fullWidth: false))
                }
            }
        }
    }
}

extension WatchDatePrecision {
    /// Short enough for a segmented control.
    var shortLabel: String {
        switch self {
        case .unknown: "Don't know"
        case .year: "Year"
        case .month: "Month"
        case .day: "Exact date"
        }
    }
}

/// "When did you watch it?" right after a one-tap Watched. Skip keeps the
/// date unknown.
struct WatchDateSheet: View {
    let titleName: String
    let onSave: (Date, WatchDatePrecision) -> Void

    @State private var precision: WatchDatePrecision
    @State private var date: Date
    @Environment(\.dismiss) private var dismiss

    init(
        titleName: String, precision: WatchDatePrecision = .unknown, date: Date = .now,
        onSave: @escaping (Date, WatchDatePrecision) -> Void
    ) {
        self.titleName = titleName
        self.onSave = onSave
        _precision = State(initialValue: precision)
        _date = State(initialValue: date)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("When did you watch \(titleName)?")
                        .font(Theme.Fonts.heading(22, relativeTo: .title2))
                        .fixedSize(horizontal: false, vertical: true)
                    WatchDatePicker(precision: $precision, date: $date)
                }
                .padding(.horizontal, Theme.Spacing.page)
                .padding(.vertical, 16)
            }
            .foregroundStyle(Theme.Colors.text)
            .background(Theme.Colors.background.ignoresSafeArea())
            .navigationTitle("Watched")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Skip") { dismiss() }
                        .accessibilityHint("Keeps the date unknown")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(date, precision)
                        dismiss()
                    }
                    .accessibilityIdentifier("watchDate.save")
                }
            }
        }
        .tint(Theme.Colors.action)
        .presentationDetents([.medium, .large])
    }
}

#Preview {
    WatchDateSheet(titleName: "Inception", precision: .month) { _, _ in }
}
