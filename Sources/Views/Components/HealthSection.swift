import SwiftUI
import UIKit

/// Settings' Apple Health switch. Turning it on asks Health for permission first; if that's
/// refused the switch stays off. If access is withdrawn later in Health, it says so.
struct HealthSection: View {
    @Environment(UserPreferences.self) private var prefs
    let sync: HealthSync
    @State private var permitted = true

    init(sync: HealthSync = HealthService.shared) {
        self.sync = sync
    }

    var body: some View {
        if sync.isAvailable {
            Section {
                Toggle(isOn: enabledBinding) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("settings_health")
                        Text("settings_health_subtitle").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("settings-health")
                if prefs.healthEnabled && !permitted {
                    Text("settings_health_no_permission").font(.caption).foregroundStyle(.red)
                        .accessibilityIdentifier("settings-health-no-permission")
                    Button(String(localized: "settings_health_open")) {
                        if let url = URL(string: "x-apple-health://") { UIApplication.shared.open(url) }
                    }
                    .font(.footnote)
                }
            }
            .onAppear {
                permitted = sync.canWrite()
                #if DEBUG
                if ScreenshotSeed.showsHealthAsAllowed { permitted = true }
                #endif
            }
        }
    }

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { prefs.healthEnabled },
            set: { enabled in
                guard enabled else {
                    prefs.healthEnabled = false
                    return
                }
                Task {
                    let granted = await sync.requestAuthorization()
                    prefs.healthEnabled = granted
                    permitted = granted
                }
            }
        )
    }
}
