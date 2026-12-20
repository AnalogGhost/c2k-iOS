import SwiftUI
import UIKit

/// Settings' run reminders: a switch, the days, and the time. Turning it on asks for notification
/// permission first; if that's refused the switch stays off and offers a way into iOS Settings.
struct RemindersSection: View {
    @Environment(UserPreferences.self) private var prefs
    @State private var denied = false

    var body: some View {
        Section {
            Toggle(isOn: enabledBinding) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("settings_reminders")
                    Text("settings_reminders_subtitle").font(.caption).foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier("settings-reminders")

            if denied {
                Text("settings_reminders_notifications_off").font(.caption).foregroundStyle(.red)
                Button(String(localized: "settings_tts_open_ios_settings")) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .font(.footnote)
            }

            if prefs.remindersEnabled {
                weekdayPicker
                DatePicker("settings_reminder_time", selection: timeBinding, displayedComponents: .hourAndMinute)
                    .accessibilityIdentifier("settings-reminder-time")
                if prefs.reminderWeekdays.isEmpty {
                    Text("settings_reminders_no_days").font(.caption).foregroundStyle(.red)
                }
            }
        }
    }

    private var weekdayPicker: some View {
        let symbols = Calendar.current.veryShortStandaloneWeekdaySymbols
        let names = Calendar.current.standaloneWeekdaySymbols
        return HStack(spacing: 6) {
            ForEach(RunReminders.orderedWeekdays(), id: \.self) { weekday in
                let on = prefs.reminderWeekdays.contains(weekday)
                Button {
                    if on { prefs.reminderWeekdays.remove(weekday) } else { prefs.reminderWeekdays.insert(weekday) }
                } label: {
                    Text(symbols[weekday - 1])
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(Circle().fill(on ? Color.accentColor : Color.secondary.opacity(0.15)))
                        .foregroundStyle(on ? Color.white : Color.primary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(names[weekday - 1])
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("reminder-day-\(weekday)")
            }
        }
        .padding(.vertical, 4)
    }

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { prefs.remindersEnabled },
            set: { enabled in
                guard enabled else {
                    prefs.remindersEnabled = false
                    return
                }
                Task {
                    let granted = await RunReminderScheduler.requestAuthorization()
                    prefs.remindersEnabled = granted
                    denied = !granted
                }
            }
        )
    }

    private var timeBinding: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: prefs.reminderMinuteOfDay / 60,
                                      minute: prefs.reminderMinuteOfDay % 60, second: 0, of: .now) ?? .now
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                prefs.reminderMinuteOfDay = (parts.hour ?? 18) * 60 + (parts.minute ?? 0)
            }
        )
    }
}
