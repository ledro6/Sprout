import Foundation

/// Сад на часах — столько, сколько им нужно показать: клички, комнаты,
/// влажность и срок. Телефон шлёт его часам после каждой записи сада, часы
/// держат у себя: и приложению, и циферблату. Файл общий для телефона и
/// часов, поэтому без типов сада — только своё.
struct Wrist: Codable, Equatable, Sendable {
    struct Pot: Codable, Equatable, Identifiable, Sendable {
        var id: String
        var name: String
        var room: String
        /// 0…1, как у растения в саду.
        var moisture: Double
        /// За сколько дней высыхает — после полива с часов срок считается
        /// от него.
        var period: Double
        /// Влажность с датчика, а не посчитана по сроку. Пусто в посылках
        /// прежних сборок — посчитана.
        var measured: Bool?
        /// С какой влажности вид считается «влажным» — у суккулентов своя.
        /// Пусто в посылках прежних сборок — общий порог.
        var wetFrom: Double?
        /// Отсрочку снимает полив или истечение срока.
        var snoozed: Date?
        /// На открытом воздухе земля сохнет с дополнительной поправкой.
        var boost: Double?

        /// Статус и сроки — тем же движком, что в приложении
        /// (`MoistureStatus`): своих порогов у часов нет.
        var status: MoistureStatus {
            MoistureStatus(moisture: moisture, wetFrom: wetFrom)
        }

        /// Полить сегодня — как «Ждут воды» на телефоне.
        var due: Bool {
            snoozed == nil && MoistureStatus.due(moisture: moisture, period: period)
        }

        /// Дней до полива — как на карточке в приложении.
        var days: Int { MoistureStatus.days(moisture: moisture, period: period) }

        var percent: Int { Int((moisture * 100).rounded()) }

        /// Земля ещё влажная — полив переспрашивает, см.
        /// `MoistureStatus.wateringGuard`.
        var wet: Bool {
            MoistureStatus.wateringGuard(moisture: moisture,
                                         wetFrom: wetFrom) != .allow
        }

        var estimated: Bool { measured != true }

        /// Те же слова, что на карточке в приложении, — и те же переводы.
        var label: String {
            if let snoozed {
                return Lang.format("%1$@ · %2$@", Lang.text("Полив"),
                                   snoozed.formatted(date: .abbreviated, time: .shortened))
            }
            return MoistureStatus.nextWatering(moisture: moisture, period: period,
                                                estimated: estimated)
        }
    }

    /// От самого сухого.
    var pots: [Pot]
    var sent: Date

    /// Сохраняем вместе с садом, пока телефон не подтвердил запись.
    struct Request: Codable, Equatable, Sendable {
        let id: String
        let plant: String
        let when: Date
        let anyway: Bool

        var message: [String: Any] {
            [Key.request: id, Key.water: plant, Key.when: when.timeIntervalSince1970,
             Key.anyway: anyway]
        }
    }

    var pending: [Request]?

    /// Отсчёт нужен и без телефона. Показание датчика по времени не меняется.
    /// На циферблате проекции не записываются поверх исходного слепка.
    func projected(at date: Date) -> Wrist {
        var current = self
        let days = max(0, date.timeIntervalSince(sent)) / 86_400
        for index in current.pots.indices {
            var pot = current.pots[index]
            if let until = pot.snoozed, until <= date { pot.snoozed = nil }
            if pot.estimated && pot.period > 0 {
                pot.moisture = max(0, pot.moisture - days * (pot.boost ?? 1) / pot.period)
            }
            current.pots[index] = pot
        }
        current.sent = max(sent, date)
        current.pots.sort { $0.moisture < $1.moisture }
        return current
    }

    /// Очередь переживает перезапуск часов и более новые слепки телефона.
    /// Подтверждение может прийти уже после следующего полива.
    mutating func receive(_ fresh: Wrist, acknowledging id: String? = nil) {
        let waiting = (pending ?? []).filter { $0.id != id }
        if !fresh.older(than: self) {
            self = fresh
            for request in waiting {
                guard let index = pots.firstIndex(where: { $0.id == request.plant })
                else { continue }
                let days = max(0, sent.timeIntervalSince(request.when)) / 86_400
                let period = pots[index].period
                let loss = period > 0 ? days * (pots[index].boost ?? 1) / period : 0
                pots[index].moisture = max(0, 1 - loss)
                pots[index].measured = nil
                pots[index].snoozed = nil
            }
            if !waiting.isEmpty { pots.sort { $0.moisture < $1.moisture } }
        }
        pending = waiting.isEmpty ? nil : waiting
    }

    /// Кого полить сегодня — тот же набор, что `MoistureStatus.needsWater`.
    var thirsty: [Pot] { pots.filter(\.due) }

    /// Полили с часов — сразу на часах, не дожидаясь телефона: он догонит.
    /// Слепок помечается мигом полива: посылка телефона, собранная раньше,
    /// его уже не перетрёт.
    /// Влажную землю — только с подтверждением (`anyway`), как на
    /// телефоне; отвечает, полилось ли.
    @discardableResult
    mutating func water(_ id: String, at moment: Date = Date(),
                        anyway: Bool = false) -> Bool {
        var current = projected(at: moment)
        guard let index = current.pots.firstIndex(where: { $0.id == id }),
              anyway || !current.pots[index].wet else {
            return false
        }
        current.pots[index].moisture = 1
        current.pots[index].measured = nil
        current.pots[index].snoozed = nil
        current.pots.sort { $0.moisture < $1.moisture }
        self = current
        return true
    }

    /// Новая посылка — только если она не старше того, что уже есть.
    func older(than other: Wrist) -> Bool { sent < other.sent }

    func encoded() -> Data? { try? JSONEncoder().encode(self) }

    static func decoded(_ data: Data) -> Wrist? {
        try? JSONDecoder().decode(Wrist.self, from: data)
    }

    /// Та же группа, что у телефона (`Store.group`), но на часах у неё своя
    /// папка — в ней сад для приложения и циферблата.
    static let group = "group.com.ledro6.sprout"

    static var file: URL? {
        #if SPROUT_PERSONAL
        // У бесплатной команды нет App Groups. Очередь и сад остаются в
        // контейнере приложения на часах, а расширение служит кнопкой запуска.
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)
            .first?.appendingPathComponent("wrist.json")
        #elseif canImport(Darwin)
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appendingPathComponent("wrist.json")
        #else
        nil
        #endif
    }

    static func read() -> Wrist? {
        guard let file, let data = try? Data(contentsOf: file) else {
            return nil
        }
        return decoded(data)
    }

    func write() {
        guard let file = Self.file, let data = encoded() else { return }
        try? data.write(to: file, options: .atomic)
    }

    /// Ключи посылок между телефоном и часами.
    enum Key {
        static let garden = "garden"
        static let request = "request"
        static let acknowledged = "acknowledged"
        static let water = "water"
        static let when = "when"
        /// Полили влажную землю, подтвердив, — см. `Garden.water`.
        static let anyway = "anyway"
    }
}
