import Foundation

/// Запись журнала: кого полили и когда. Время настоящее, а не садовое: по
/// садовым часам «сегодня» кончалось бы втрое чаще настоящего.
/// Какой была земля до полива, по ответу хозяина.
enum Soil: String, Codable, Hashable, Sendable {
    case dry, fine, wet
}

struct Watering: Codable, Hashable, Sendable {
    var plant: Plant.ID
    var when: Date
    /// Сколько воды оставалось в земле в миг полива — по этому видно, что
    /// поливают раньше срока, см. `Rhythm`. В журналах прежних сборок пусто.
    var left: Double? = nil

    /// Номер записи в общем саду — один на всех телефонах семьи. Пусто у
    /// записей прежних сборок и у поливов из виджета и часов: номер с
    /// подписью им ставит `Family.settle`.
    var id: String? = nil

    /// Кто полил — имя из профиля поливавшего. Пусто, пока сад не общий.
    var by: String? = nil

    /// Номер поливавшего в iCloud: по нему свои поливы не подписываются.
    var hand: String? = nil

    /// «Полила», а не «Полил».
    var she: Bool? = nil

    /// Лишний полив: земля была влажной, полили, подтвердив. Он есть в
    /// журнале, но не идёт в серию, задания, опыт, награды и «вовремя». В
    /// журналах прежних сборок пусто — их поливы не пересчитываются.
    var extra: Bool? = nil

    /// Полив, который засчитывается, — не лишний.
    var counts: Bool { extra != true }

    /// Ответ «Как земля была?» после полива рукой. Пусто — не спрашивали
    /// или не ответили; в журналах прежних сборок пусто.
    var soil: Soil? = nil

    /// Номер полива неизменен. Время и ответ о почве могут править порознь
    /// на разных устройствах. В старых журналах обе отметки пусты.
    var moved: Date? = nil
    var soilEdited: Date? = nil

    /// Правка должна обогнать исходную, даже если часы устройств расходятся.
    static func stamp(after previous: Date?, now: Date) -> Date {
        max(now, (previous ?? .distantPast).addingTimeInterval(0.001))
    }

    /// Та же запись — по растению и мигу: доля воды в сравнении не участвует.
    func same(_ other: Watering) -> Bool {
        plant == other.plant && when == other.when
    }
}

struct Tally: Identifiable, Hashable, Sendable {
    var name: String
    var count: Int

    var id: String { name }
}

struct Chore: Identifiable, Hashable, Sendable {
    var day: Date
    var count: Int

    var id: Date { day }
}

/// Всё, что сад может рассказать о поливах. Считается из журнала, а не
/// копится счётчиками, которые рано или поздно разошлись бы с ним.
struct Score: Sendable {
    var total = 0
    var today = 0
    var week = 0

    var streak = 0
    var best = 0
    /// Серия только что прервалась — по честным правилам (`Fair`).
    var broke = false

    var rooms: [Tally] = []
    var plants: [Tally] = []

    /// Две недели от старого к новому, пустые дни тоже: без них график врал
    /// бы о промежутках.
    var days: [Chore] = []

    static let span = 14

    /// Календарь и «сейчас» — снаружи, чтобы прогон модели не зависел от
    /// часового пояса и дня запуска.
    /// `fair` — дата честных правил (`Fair`): с неё серия — хорошие дни
    /// подряд, а не дни с поливом; пусто — прежние правила.
    static func of(_ log: [Watering], rooms: [Room],
                   now: Date = Date(), fair: Date? = Fair.from,
                   calendar: Calendar = .current) -> Score {
        var score = Score()
        score.total = log.count

        let midnight = calendar.startOfDay(for: now)
        score.today = log.count { calendar.isDate($0.when, inSameDayAs: now) }
        let weekAgo = calendar.date(byAdding: .day, value: -6, to: midnight)
            ?? midnight
        score.week = log.count { $0.when >= weekAgo }

        var byDay: [Date: Int] = [:]
        for note in log where note.counts {
            let day = calendar.startOfDay(for: note.when)
            byDay[day, default: 0] += 1
        }
        score.streak = Self.streak(from: midnight, days: Set(byDay.keys),
                                   calendar: calendar)
        score.best = Self.best(days: Set(byDay.keys), calendar: calendar)
        if let fair {
            let run = Fair.run(log, rooms: rooms, from: fair, now: now,
                               calendar: calendar)
            score.streak = run.streak
            score.best = run.best
            score.broke = run.broke
        }

        score.days = (0 ..< Self.span).reversed().compactMap { back in
            guard let day = calendar.date(byAdding: .day, value: -back,
                                          to: midnight) else { return nil }
            return Chore(day: day, count: byDay[day] ?? 0)
        }

        var byPlant: [Plant.ID: Int] = [:]
        for note in log { byPlant[note.plant, default: 0] += 1 }
        score.rooms = rooms.map { room in
            Tally(name: room.name,
                  count: room.plants.reduce(0) { $0 + (byPlant[$1.id] ?? 0) })
        }
        .filter { $0.count > 0 }
        .sorted { ($0.count, $1.name) > ($1.count, $0.name) }

        score.plants = rooms.flatMap(\.plants)
            .map { Tally(name: $0.name, count: byPlant[$0.id] ?? 0) }
            .filter { $0.count > 0 }
            .sorted { ($0.count, $1.name) > ($1.count, $0.name) }

        return score
    }

    /// Сегодняшний пропуск череду не рвёт — день не кончился; рвёт
    /// пропущенный вчерашний.
    private static func streak(from midnight: Date, days: Set<Date>,
                               calendar: Calendar) -> Int {
        var day = midnight
        if !days.contains(day) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1,
                                                to: day),
                  days.contains(yesterday)
            else { return 0 }
            day = yesterday
        }
        var run = 0
        while days.contains(day) {
            run += 1
            guard let before = calendar.date(byAdding: .day, value: -1,
                                             to: day) else { break }
            day = before
        }
        return run
    }

    private static func best(days: Set<Date>, calendar: Calendar) -> Int {
        var longest = 0
        for day in days {
            // Считаем только от начала череды, иначе каждый её день
            // пересчитывал бы её заново.
            let before = calendar.date(byAdding: .day, value: -1, to: day)
            if let before, days.contains(before) { continue }
            var run = 0
            var walk = day
            while days.contains(walk) {
                run += 1
                guard let next = calendar.date(byAdding: .day, value: 1,
                                               to: walk) else { break }
                walk = next
            }
            longest = max(longest, run)
        }
        return longest
    }
}
