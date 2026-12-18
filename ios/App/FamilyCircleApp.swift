import SwiftUI
import UserNotifications

@main
struct FamilyCircleApp: App {
    @StateObject private var ble = BLEManager.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Start Bluetooth at launch so state restoration identifiers exist
        // and iOS can relaunch us for Bluetooth events in background.
        BLEManager.shared.start()
        UNUserNotificationCenter.current().requestAuthorization(
            options: [.alert, .sound, .badge]) { _, _ in }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(ble)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        ble.start()
                        ble.drainOutboxToKnownPeers()
                    }
                }
        }
    }
}
