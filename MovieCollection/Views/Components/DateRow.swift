//
//  DateRow.swift
//  MovieCollection
//
//  Purpose: A label with a date button on the right that always reads like
//  "Nov 9, 2026" (the app's date style). Tapping it opens a calendar. The
//  system's compact date picker picks its own format, sometimes "11/9/26",
//  so it isn't used directly.
//  Used in: DiscLocationPicker, the watch sheet, and the add form.
//

import SwiftUI

struct DateRow: View {
    let label: String
    @Binding var selection: Date
    /// The earliest date allowed, if any.
    var earliest: Date? = nil
    /// The latest date allowed, if any (for example today, for watches).
    var latest: Date? = nil

    @State private var isPicking = false

    var body: some View {
        HStack {
            Text(label)
            Spacer(minLength: 12)
            Button {
                isPicking = true
            } label: {
                Text(selection.displayText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Theme.Colors.text.opacity(0.07), in: .capsule)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(label), \(selection.displayText)")
            .accessibilityHint("Opens a calendar")
            .popover(isPresented: $isPicking) {
                DatePicker(label, selection: $selection, in: range, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .tint(Theme.Colors.action)
                    .padding()
                    .frame(minWidth: 320)
                    // A small popover on iPhone too, not a full sheet.
                    .presentationCompactAdaptation(.popover)
            }
        }
        .font(Theme.Fonts.body(16))
    }

    private var range: ClosedRange<Date> {
        (earliest ?? .distantPast)...(latest ?? .distantFuture)
    }
}

#Preview {
    @Previewable @State var since = Date.now
    @Previewable @State var due = Calendar.current.date(byAdding: .day, value: 14, to: .now)!
    VStack(spacing: 16) {
        DateRow(label: "Since", selection: $since, latest: .now)
        DateRow(label: "Due back on", selection: $due, earliest: Calendar.current.startOfDay(for: .now))
    }
    .padding()
    .themedScreen()
}
