import Foundation
import WatchConnectivity

/// Контекст несёт последний сад. Посылки с поливами подтверждаем отдельно:
/// при потере ответа часы повторят полив с тем же временем и номером.
final class WatchLink: NSObject, WCSessionDelegate {
    static let shared = WatchLink()

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    @MainActor
    func send() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired,
              session.isWatchAppInstalled,
              let data = snapshot() else { return }
        try? session.updateApplicationContext([Wrist.Key.garden: data])
    }

    /// Приложение могло спать, а за это время сад изменил виджет.
    /// Закрытый файл после перезапуска телефона не означает, что сад пуст.
    @MainActor
    private func snapshot() -> Data? {
        let garden = Garden.shared
        guard !garden.locked, !garden.damaged, !garden.saveFailed else { return nil }
        garden.reload()
        garden.advance()
        return Wrist.of(garden.rooms).encoded()
    }

    @MainActor
    private func process(_ note: [String: Any]) -> [String: Any] {
        let garden = Garden.shared
        guard !garden.locked, !garden.damaged, !garden.saveFailed else { return [:] }
        let request = note[Wrist.Key.request] as? String
        if let plant = note[Wrist.Key.water] as? String {
            let now = Date()
            let when = (note[Wrist.Key.when] as? Double)
                .map(Date.init(timeIntervalSince1970:)) ?? now
            let anyway = note[Wrist.Key.anyway] as? Bool ?? false
            guard when.timeIntervalSince1970.isFinite else { return [:] }
            garden.reload()
            garden.advance(to: now)
            water(plant, at: min(when, now), receivedAt: now, anyway: anyway)
        }
        guard let data = snapshot() else { return [:] }
        var result: [String: Any] = [Wrist.Key.garden: data]
        result[Wrist.Key.acknowledged] = request
        return result
    }

    /// Запоздалый полив не отменяет более свежий полив или показание
    /// датчика. Повтор посылки не должен ещё раз увлажнить землю.
    @MainActor
    private func water(_ id: String, at moment: Date, receivedAt now: Date,
                       anyway: Bool) {
        let garden = Garden.shared
        guard let plant = garden.plant(id: id),
              Twin.index(id, at: moment, in: garden.log) == nil else { return }
        let newer = garden.log.contains { $0.plant == id && $0.when > moment }
        let added: Bool
        if newer || (!plant.estimated && (plant.wet ?? .distantPast) > moment) {
            added = garden.addPast(id, at: moment, now: now)
        } else {
            added = garden.water(id, at: moment, receivedAt: now, anyway: anyway) != nil
        }
        if added { Journal.shared.waterTap(.watch) }
    }

    func session(_ session: WCSession,
                 activationDidCompleteWith state: WCSessionActivationState,
                 error: (any Error)?) {
        guard state == .activated else { return }
        Task { @MainActor in self.send() }
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.send() }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any],
                 replyHandler: @escaping ([String: Any]) -> Void) {
        Task { @MainActor in replyHandler(self.process(message)) }
    }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        guard userInfo[Wrist.Key.water] is String else { return }
        Task { @MainActor in
            let reply = self.process(userInfo)
            guard !reply.isEmpty, session.activationState == .activated else { return }
            if reply[Wrist.Key.acknowledged] != nil {
                session.transferUserInfo(reply)
            } else {
                // На часах прежней версии подтверждения ещё нет.
                try? session.updateApplicationContext(reply)
            }
        }
    }
}
