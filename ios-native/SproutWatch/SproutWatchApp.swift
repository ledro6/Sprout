import SwiftUI

/// Sprout на часах: кого полить — от самого сухого, и полив с запястья.
/// Сада своего у часов нет: его присылает телефон (`Wristband`).
@main
struct SproutWatchApp: App {
    init() {
        // WatchConnectivity может запустить процесс в фоне до первого окна.
        _ = Wristband.shared
    }

    var body: some Scene {
        WindowGroup {
            GardenList()
        }
    }
}
