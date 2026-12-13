import SwiftUI
import UIKit
import UserNotifications

/// More > Notifications: new-shiur alerts (on or off, which shiurim, how often)
/// and messages from Hashevaynu sent through OneSignal.
struct NotificationSettingsView: View {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("notify.enabled") private var enabled = true
    @AppStorage("notify.kind") private var kind = NewShiurNotifier.Kind.all.rawValue
    @AppStorage("notify.everyUpload") private var everyUpload = false
    @State private var status: UNAuthorizationStatus = .notDetermined
    @State private var announcements = PushService.announcementsOn

    private var allowed: Bool { status == .authorized || status == .provisional || status == .ephemeral }

    var body: some View {
        List {
            if status == .denied {
                Section {
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                    .foregroundStyle(Color.appBlue)
                } footer: {
                    Text("Notifications are off for Hashevaynu in the iPhone’s Settings. Turn them on there to get alerts.")
                        .foregroundStyle(Color.appSecondary)
                }
            }

            Section {
                Toggle("New shiurim", isOn: Binding(
                    get: { enabled && status != .denied },
                    set: { on in
                        enabled = on
                        if on && status == .notDetermined { Task { await ask() } }
                    }))
                    .tint(.green)
                    .disabled(status == .denied)
                if enabled && status != .denied {
                    Picker("Notify me about", selection: $kind) {
                        ForEach(NewShiurNotifier.Kind.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    Picker("How often", selection: $everyUpload) {
                        Text("Once a day").tag(false)
                        Text("Each new upload").tag(true)
                    }
                }
            } header: {
                Text("New uploads").foregroundStyle(Color.appSecondary)
            } footer: {
                Text("iPhone checks for new shiurim in the background a few times a day, so an alert can come a little after the upload. No alerts on Shabbos.")
                    .foregroundStyle(Color.appSecondary)
            }

            if PushService.isConfigured {
                Section {
                    Toggle("Announcements & events", isOn: Binding(
                        get: { announcements && status != .denied },
                        set: { on in
                            announcements = on
                            PushService.setAnnouncements(on)
                            if on && status == .notDetermined { Task { await ask() } }
                        }))
                        .tint(.green)
                        .disabled(status == .denied)
                } header: {
                    Text("From Hashevaynu").foregroundStyle(Color.appSecondary)
                } footer: {
                    Text("News, schedules and special shiurim sent by Hashevaynu.")
                        .foregroundStyle(Color.appSecondary)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .tint(.primary)
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.inline)
        .task { await readStatus() }
        // Back from the iPhone's Settings: show what changed there.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await readStatus() } }
        }
    }

    private func readStatus() async {
        status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        announcements = PushService.announcementsOn
    }

    private func ask() async {
        await PushService.requestPermission()
        await readStatus()
    }
}
