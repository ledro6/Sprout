import AppKit
import CloudKit
import SwiftUI

func macText(_ ru: String, _ en: String) -> String {
    Bundle.main.preferredLocalizations.first?.hasPrefix("ru") == true ? ru : en
}

@MainActor
private final class MacCloudDelegate: NSObject, NSApplicationDelegate {
    func application(_ application: NSApplication,
                     userDidAcceptCloudKitShareWith metadata: CKShare.Metadata) {
        guard Kinship.enabled, !Garden.shared.locked, !Garden.shared.damaged,
              !Garden.shared.saveFailed else { return }
        Kinship.shared.accept(metadata)
    }
}

@main
struct SproutMacApp: App {
    @NSApplicationDelegateAdaptor(MacCloudDelegate.self) private var delegate
    @Environment(\.scenePhase) private var phase

    init() {
        Garden.saved = { Task { @MainActor in Kinship.shared.nudge() } }
        Season.settle(on: Settings.shared.seasons)
        Garden.shared.advance()
        Kinship.shared.launch()
    }

    var body: some Scene {
        Window("Sprout", id: "garden") {
            MacGardenWindow()
                .frame(minWidth: 850, minHeight: 540)
                .task(id: phase) {
                    guard phase == .active else { return }
                    Garden.shared.unlock()
                    Kinship.shared.wake()
                    while !Task.isCancelled {
                        Season.settle(on: Settings.shared.seasons)
                        Garden.shared.advance()
                        do { try await Task.sleep(for: .seconds(60)) }
                        catch { return }
                    }
                }
        }
        .defaultSize(width: 1130, height: 750)
        .windowResizability(.contentMinSize)
        .commands { SidebarCommands() }

        SwiftUI.Settings {
            MacPreferences()
        }
    }
}

private struct MacPreferences: View {
    private let cloud = Kinship.shared
    private let garden = Garden.shared
    @State private var leave = false

    var body: some View {
        Form {
            Section("iCloud") {
                if Kinship.enabled {
                    if cloud.mode == .guest {
                        Label(macText("Семейный сад", "Shared garden"), systemImage: "person.2")
                        Button(macText("Выйти из сада…", "Leave garden…"), role: .destructive) {
                            leave = true
                        }
                    } else {
                        Toggle(macText("Сад в iCloud", "Garden in iCloud"), isOn: Binding(
                            get: { cloud.mode == .own },
                            set: { cloud.setOwn($0) }
                        ))
                        Text(macText(
                            "Включите «Сад в iCloud» и на iPhone с тем же аккаунтом Apple. Комнаты, растения, архив, уход, поливы и фотографии объединятся. Отключение сохранит локальную копию.",
                            "Enable Garden in iCloud on your iPhone with the same Apple Account. Rooms, plants, archive, care, watering and photos will merge. Turning sync off keeps a local copy."))
                        .font(.callout).foregroundStyle(.secondary)
                    }
                    if cloud.mode != .off {
                        Button(macText("Синхронизировать сейчас", "Sync now")) {
                            Task { await cloud.syncNow() }
                        }
                    }
                    MacCloudStatus()
                } else {
                    Text(macText(
                        "Эта сборка хранит сад на Mac. Для автоматической синхронизации нужны подписанные сборки Sprout Mac iCloud и Sprout iCloud. Перенести копию вручную можно через iCloud Drive.",
                        "This build keeps your garden on this Mac. Automatic sync requires signed Sprout Mac iCloud and Sprout iCloud builds. You can transfer a copy manually using iCloud Drive."))
                }
            }
            .disabled(cloud.busy || garden.damaged || garden.locked || garden.saveFailed)
            GardenTransfer()
            Section(macText("Уход", "Care")) {
                Toggle(macText("Учитывать время года", "Adjust for seasons"), isOn: Binding(
                    get: { Settings.shared.seasons },
                    set: { value in
                        garden.advance()
                        Settings.shared.seasons = value
                        Season.settle(on: value)
                    }
                ))
            }
        }
        .formStyle(.grouped)
        .frame(width: 490, height: 520)
        .alert(macText("Выйти из семейного сада?", "Leave the shared garden?"), isPresented: $leave) {
            Button(macText("Выйти", "Leave"), role: .destructive) { Task { await cloud.leave() } }
            Button(macText("Отмена", "Cancel"), role: .cancel) {}
        } message: {
            Text(macText("Ваш прежний сад вернётся на Mac.", "Your previous garden will return to this Mac."))
        }
    }
}

struct MacCloudStatus: View {
    private let cloud = Kinship.shared

    var body: some View {
        if Kinship.enabled {
            switch cloud.status {
            case .idle:
                if cloud.mode == .off {
                    Label(macText("Подключить iCloud", "Connect iCloud"), systemImage: "icloud")
                } else {
                    Label("iCloud", systemImage: "icloud")
                }
            case .joining, .syncing:
                Label(macText("Синхронизация…", "Syncing…"), systemImage: "arrow.triangle.2.circlepath.icloud")
            case .synced(let date):
                Label("iCloud · " + date.formatted(date: Calendar.current.isDateInToday(date) ? .omitted : .abbreviated,
                                                    time: .shortened), systemImage: "checkmark.icloud")
            case .trouble(let text), .note(let text):
                Label(text.replacingOccurrences(of: "на этом телефоне", with: "на этом Mac")
                    .replacingOccurrences(of: "на телефоне", with: "на Mac")
                    .replacingOccurrences(of: "iPhone", with: "Mac"), systemImage: "icloud")
            }
        } else {
            Label(macText("На этом Mac", "On this Mac"), systemImage: "desktopcomputer")
        }
    }
}
