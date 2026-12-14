import SwiftUI
import UIKit
import UserNotifications

/// More > Notifications: new-shiur alerts (on or off, which shiurim, how often).
/// Messages from Hashevaynu sent through OneSignal stay on; there's no switch for them here.
struct NotificationSettingsView: View {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("notify.enabled") private var enabled = true
    @AppStorage("notify.kind") private var kind = NewShiurNotifier.Kind.all.rawValue
    @AppStorage("notify.everyUpload") private var everyUpload = false
    @State private var status: UNAuthorizationStatus = .notDetermined

    private var device: String { UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone" }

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
                    Text("Notifications are off for Hashevaynu in the \(device)’s Settings. Turn them on there to get alerts.")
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
                Text("\(device) checks for new shiurim in the background a few times a day, so an alert can come a little after the upload. No alerts on Shabbos.")
                    .foregroundStyle(Color.appSecondary)
            }
        }
        // The same off-white page as More, around the white rows.
        .appBackground()
        .tint(.primary)
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.inline)
        .withMiniPlayer()
        .task { await readStatus() }
        // Back from the iPhone's Settings: show what changed there.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await readStatus() } }
        }
    }

    private func readStatus() async {
        status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    private func ask() async {
        await PushService.requestPermission()
        await readStatus()
    }
}
