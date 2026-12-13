import Foundation
import Observation
import WatchConnectivity
import WidgetKit

/// Общий с циферблатом слепок. Очередь поливов записываем тем же файлом
/// до отправки: часы могут уснуть до активации WCSession или до ответа.
@MainActor
@Observable
final class Wristband {
    static let shared = Wristband()

    private(set) var wrist: Wrist?
    @ObservationIgnored private let relay = Relay()

    private init() {
        wrist = Wrist.read()
        relay.start()
    }

    func take(_ data: Data, acknowledging id: String?) {
        guard let fresh = Wrist.decoded(data) else { return }
        var current = wrist ?? fresh
        current.receive(fresh, acknowledging: id)
        if current != wrist { keep(current) }
    }

    func water(_ id: String, anyway: Bool = false) -> Bool {
        let now = Date()
        guard var current = wrist,
              current.water(id, at: now, anyway: anyway) else { return false }
        let request = Wrist.Request(id: UUID().uuidString, plant: id,
                                    when: now, anyway: anyway)
        current.pending = (current.pending ?? []) + [request]
        keep(current)
        relay.deliver(request)
        return true
    }

    func refresh() {
        relay.refresh(wrist?.pending ?? [])
    }

    private func keep(_ fresh: Wrist) {
        wrist = fresh
        fresh.write()
        WidgetCenter.shared.reloadAllTimelines()
    }
}

/// Система вызывает делегат в фоне. Состояние отправки меняем на главной
/// очереди, вместе с садом.
final class Relay: NSObject, WCSessionDelegate {
    @MainActor private var sending: Set<String> = []

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    @MainActor
    func refresh(_ waiting: [Wrist.Request]) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else {
            session.activate()
            return
        }
        for request in waiting { deliver(request) }
        guard session.isReachable else { return }
        // Нужен свежий сад и при первой установке, и после полива с виджета.
        session.sendMessage([Wrist.Key.garden: true], replyHandler: Self.receive, errorHandler: nil)
    }

    @MainActor
    func deliver(_ request: Wrist.Request) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated,
              !sending.contains(request.id),
              !session.outstandingUserInfoTransfers.contains(where: {
                  $0.userInfo[Wrist.Key.request] as? String == request.id
              }) else { return }
        guard session.isReachable else {
            session.transferUserInfo(request.message)
            return
        }
        sending.insert(request.id)
        session.sendMessage(request.message, replyHandler: { reply in
            Self.receive(reply)
            Task { @MainActor in self.sending.remove(request.id) }
        }, errorHandler: { _ in
            Task { @MainActor in
                self.sending.remove(request.id)
                if session.activationState == .activated {
                    session.transferUserInfo(request.message)
                }
            }
        })
    }

    private static func receive(_ note: [String: Any]) {
        guard let data = note[Wrist.Key.garden] as? Data else { return }
        let id = note[Wrist.Key.acknowledged] as? String
        Task { @MainActor in Wristband.shared.take(data, acknowledging: id) }
    }

    func session(_ session: WCSession,
                 activationDidCompleteWith state: WCSessionActivationState,
                 error: (any Error)?) {
        guard state == .activated else { return }
        Self.receive(session.receivedApplicationContext)
        Task { @MainActor in Wristband.shared.refresh() }
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        if session.isReachable {
            Task { @MainActor in Wristband.shared.refresh() }
        }
    }

    func session(_ session: WCSession,
                 didReceiveApplicationContext context: [String: Any]) {
        Self.receive(context)
    }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        Self.receive(userInfo)
    }
}
