import Foundation

/// Насколько сухо — для тени карточки: ниже 40% тень оранжевая, ниже 20%
/// красная. Силу тени считает `alarm` — плавно, без ступеней. Пороги — у
/// статуса (`MoistureStatus`): что значит «сухо», решает он один.
enum Thirst {
    case calm
    case warn
    case alarm

    static let warnBelow = MoistureStatus.soonBelow
    static let alarmBelow = MoistureStatus.urgentBelow

    init(moisture: Double) {
        switch moisture {
        case ..<Self.alarmBelow: self = .alarm
        case ..<Self.warnBelow: self = .warn
        default: self = .calm
        }
    }
}

/// Откуда влажность: измерил датчик или посчитал срок.
enum MoistureSource: String, Codable, Hashable, Sendable {
    /// Последнее показание датчика: между показаниями не сохнет.
    case sensor
    /// Посчитано по сроку от полива — или задано вопросом при посадке.
    case estimate
}

/// Последний разбор «Что с ним?»: что нашли и насколько уверенно. Беды — как
/// raw-значения `Finding.Kind` (сам тип — в Ailment.swift, его нет в
/// виджете, а этот файл там нужен).
struct Diagnosis: Codable, Hashable, Sendable {
    var date: Date
    var kinds: [String]
    /// 0…1 — по самой сильной находке.
    var confidence: Double
}

/// Снимок растения на дату — файл в `Shots`, см. `Plant.snaps`.
struct Snap: Codable, Hashable, Sendable {
    var date: Date
    var file: String
}

/// Заметка с датой, см. `Plant.jots`.
struct Jot: Codable, Hashable, Sendable {
    var date: Date
    var text: String
}

struct Plant: Identifiable, Hashable, Codable {
    let id: String
    var name: String
    var species: String
    /// 0…1; полив возвращает к единице.
    var moisture: Double
    /// За сколько суток почва высыхает досуха — свой таймер у каждого
    /// растения.
    var dryingDays: Double
    var addedOn: DateComponents
    var photo: String = "monstera"

    /// Имя снимка хозяина, см. `Shots`; у макетных растений пусто.
    /// Необязательное — так сады прежних сборок читаются как были.
    var shot: String?

    /// Портрет из Image Playground — имя файла там же, в `Shots`. Есть —
    /// он обложка растения вместо снимка, см. `cover`; снимок остаётся для
    /// диагностики и модели в AR.
    var portrait: String?

    /// Что показывать на карточке и экране растения: портрет, иначе снимок
    /// хозяина; пусто — рисунок вида (`photo`).
    var cover: String? { portrait ?? shot }

    /// Файлы растения на диске — уходят вместе с ним: снимок, портрет и
    /// снимки «до» и «после» плана лечения.
    var files: [String] {
        [shot, portrait].compactMap { $0 } + snaps.map(\.file)
            + (treatment?.files ?? [])
    }

    /// Заметка хозяина. Необязательная по той же причине, что и `shot`.
    /// Теперь она первая в ленте `journal`, см. `legacyJot`.
    var note: String?

    /// Фото по датам — лента «Фото и заметки». Хранится опционально, чтобы
    /// сады прежних сборок читались без этого поля; `snaps` отдаёт пусто
    /// вместо `nil`. По возрастанию даты.
    var snapLog: [Snap]?
    var snaps: [Snap] {
        get { snapLog ?? [] }
        set { snapLog = newValue.isEmpty ? nil : newValue }
    }

    /// Заметки с датами — так же, как `snaps`.
    var jotLog: [Jot]?
    var jots: [Jot] {
        get { jotLog ?? [] }
        set { jotLog = newValue.isEmpty ? nil : newValue }
    }

    /// Старая `note` как запись ленты: датой заведения растения. Пусто, если
    /// заметки нет.
    var legacyJot: Jot? {
        guard let note, !note.isEmpty else { return nil }
        let start = Calendar(identifier: .gregorian).date(from: addedOn) ?? .distantPast
        return Jot(date: start, text: note)
    }

    /// Лента заметок: старая первой, дальше датированные по возрастанию.
    var journal: [Jot] {
        (legacyJot.map { [$0] } ?? []) + jots.sorted { $0.date < $1.date }
    }

    /// Чертёж своей объёмной модели — по снимку, по просьбе хозяина; нет —
    /// готовая модель вида, см. `blueprint`.
    var plan: Blueprint?

    /// Скан растения — имя файла USDZ, см. `Scans`. Есть — AR ставит его, а
    /// не модель по чертежу.
    var scan: String?

    /// Подкормка и пересадка. Пусто в садах прежних сборок — тогда сроки
    /// вида, см. `tending`.
    var care: Care?

    /// Отклонённое предложение срока — чтобы не повторять его, см. `Rhythm`.
    var quiet: Double?

    /// Датчик влажности в горшке; есть — влажность берётся с него, а не
    /// считается по сроку.
    var sensor: Sensor?

    /// Откуда нынешняя влажность. Пусто в садах прежних сборок и после
    /// полива рукой — посчитана (`estimate`). Ставит датчик, снимает полив
    /// и отвязка датчика; см. `estimated`.
    var source: MoistureSource?

    /// Когда хозяин в последний раз правил растение: кличку, вид, срок,
    /// снимок, заметку, комнату или место в ней. В общем саду (`Family`) из
    /// двух правок одного растения побеждает поздняя. Пусто в садах прежних
    /// сборок — такая правка старше любой.
    var edited: Date?

    /// Когда влажность задало событие, а не высыхание: полив и его отмена,
    /// дождь, датчик, новый срок. Поливы двоих не спорят с правкой третьего.
    var wet: Date?

    /// Когда трогали уход: подкормили, пересадили, опрыскали, сменили сроки.
    var tended: Date?

    /// Место в комнате для общего сада: порядок массива у каждого телефона
    /// свой, а место числом одно на всех. Ставит `Family.settle`.
    var rank: Double?

    /// План лечения после «Что с ним?», см. `Treatment`. Пусто — не лечится;
    /// в садах прежних сборок его нет. Правка плана — правка ухода
    /// (`tended`).
    var treatment: Treatment?

    /// Последний разбор «Что с ним?»: с ним сравнивают следующий снимок.
    /// Пусто — не разбирали, и в садах прежних сборок. Живёт на этом
    /// телефоне: отдельно в общий сад не едет и правкой ухода не считается.
    var lastDiagnosis: Diagnosis?

    /// Когда растение ушло в архив: «Растение погибло — в архив». Пусто у
    /// живых и в садах прежних сборок. Архивные лежат в `Garden.archive`, а
    /// не в комнатах, поэтому не попадают ни в «что полить», ни в «Сад
    /// сегодня», ни в серию; в общем саду поле едет в записи растения и
    /// сливается по `edited`, как кличка.
    var archived: Date?

    /// «Отложить на день»: до этого момента растение не считается ждущим
    /// воды (`needsWaterToday`). Полили — отсрочка снимается. Пусто у всех и
    /// в садах прежних сборок; в общем саду едет в записи растения и сливается
    /// по `edited`, как кличка.
    var snoozed: Date?

    /// «На час» просит повтор в момент окончания отсрочки, даже если
    /// очередное утреннее напоминание будет лишь завтра.
    var repeatWhenDue: Bool?

    /// «Не напоминать об этом растении» из уведомления: о поливе не шлём.
    /// Полив не трогает; снимается в настройках растения.
    var hushed: Bool?

    /// Уход со сроками вида там, где своих нет: мелкого ухода в садах
    /// прежних сборок не было.
    var tending: Care {
        var tending = care ?? .usual(for: blueprint.preset)
        if tending.duties == nil {
            tending.duties = Care.duties(for: blueprint.preset)
        }
        return tending
    }

    /// Срок с поправкой на время года и погоду — им сохнет земля и
    /// считаются подписи.
    var period: Double { dryingDays * Season.stretch * Climate.stretch }

    /// Из влажности, а не хранится: два числа рано или поздно разошлись бы.
    var daysUntilWatering: Int {
        MoistureStatus.days(moisture: moisture, period: period)
    }

    var thirst: Thirst { Thirst(moisture: moisture) }

    /// 0 на пороге, 1 у сухой земли. Без ступеней: они читались бы щелчком.
    var alarm: Double {
        guard moisture < Thirst.warnBelow else { return 0 }
        return min(1, (Thirst.warnBelow - moisture) / Thirst.warnBelow)
    }

    /// Процент на экране: с датчика — как есть, посчитанный — «≈N%».
    var moistureLabel: String {
        MoistureStatus.percent(moisture, estimated: estimated)
    }

    /// Подпись срока — словами статуса, см. `MoistureStatus.nextWatering`.
    var wateringLabel: String { nextWateringText }

    /// Дата — по-местному: у кого «2.11.2024», у кого «11/2/2024».
    var addedLabel: String {
        let day = Calendar(identifier: .gregorian).date(from: addedOn) ?? Date()
        return Lang.format("Добавлен %@", day.formatted(
            Date.FormatStyle(date: .numeric, time: .omitted)
                .locale(Lang.locale)))
    }

    /// Измеренная датчиком влажность по таймеру не сохнет: до нового
    /// показания стоит последнее — иначе «датчик» показывал бы расчёт.
    mutating func dry(days: Double) {
        guard dryingDays > 0, days > 0 else { return }
        if estimated { moisture = max(0, moisture - days / period) }
        var tended = tending
        tended.pass(days: days, growing: Season.growing)
        care = tended
    }

    /// Отметки после правки `old` → `self`: что поменялось, то и отмечено
    /// мигом `now`. Высыхание сюда не ходит — оно не правка.
    mutating func stamp(since old: Plant, at now: Date = Date()) {
        if moisture != old.moisture { wet = now }
        if care != old.care || treatment != old.treatment { tended = now }
        if Self.plain(self) != Self.plain(old) { edited = now }
    }

    /// Растение без того, что меняется само или живёт только на этом
    /// телефоне: влажности, ухода, датчика, скана и отметок.
    static func plain(_ plant: Plant) -> Plant {
        var plain = plant
        plain.moisture = 0
        plain.care = nil
        plain.treatment = nil
        plain.lastDiagnosis = nil
        plain.sensor = nil
        plain.source = nil
        plain.scan = nil
        plain.edited = nil
        plain.wet = nil
        plain.tended = nil
        return plain
    }

    /// Новый срок считается от того же полива: сколько дней земля уже сохла,
    /// столько и остаётся, а влажность пересчитывается под новый срок. Иначе
    /// сухой кактус, переставленный с недели на месяц, так и стоял бы сухим.
    mutating func retime(_ days: Double) {
        guard days > 0, days != dryingDays else { return }
        let dried = (1 - moisture) * dryingDays
        dryingDays = days
        moisture = min(1, max(0, 1 - dried / days))
    }

    /// От клички: у соседних сухих растений пульс не должен совпадать — в
    /// такт это читается поломкой.
    var pulsePhase: Double {
        let sum = id.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        return Double(sum % 97) / 97
    }

    /// Номер случайный: кличек бывает две одинаковых.
    /// Номер можно дать свой — чертёж модели берёт из него зерно ещё до
    /// посадки.
    static func new(name: String, species: String, dryingDays: Double,
                    photo: String = "monstera", shot: String? = nil,
                    traits: Traits? = nil, id: String = UUID().uuidString,
                    moisture: Double = 1, on day: Date = Date(),
                    calendar: Calendar = .current) -> Plant {
        Plant(id: id, name: name, species: species,
              moisture: min(max(moisture, 0), 1), dryingDays: dryingDays,
              addedOn: calendar.dateComponents([.year, .month, .day],
                                               from: day),
              photo: photo, shot: shot,
              plan: traits.map {
                  Blueprint(preset: .of(species), traits: $0, seed: id)
              })
    }
}

struct Room: Identifiable, Hashable, Codable {
    var id: String { name }
    var name: String
    var plants: [Plant]

    /// Комната на даче, см. `Dacha`. Необязательное, как `Plant.shot`: сады
    /// прежних сборок читаются как были.
    var dacha: Bool?

    /// Постоянный ключ комнаты в общем саду: имя можно сменить, а комната
    /// та же. Ставит `Family.settle`; в садах прежних сборок пусто.
    var key: String?

    /// Когда правили имя, дачу или место комнаты, — см. `Plant.edited`.
    var edited: Date?

    /// Место в списке комнат — как `Plant.rank`.
    var rank: Double?
}

/// Что убрали из сада и откуда. Номер комнаты — на случай, если за отсчёт её
/// не стало, см. `Garden.putBack`.
struct Removal: Equatable {
    var plant: Plant
    var room: String
    var roomIndex: Int
    var index: Int
}

/// Растение в архиве и где оно стояло: в эту комнату оно вернётся.
struct Archived: Codable, Hashable {
    var plant: Plant
    var room: String
    /// Ключ комнаты в общем саду, см. `Room.key`.
    var key: String?
}

/// Полив, который ещё можно отменить: влажность до него и запись в журнале.
struct Pour: Equatable {
    var plant: Plant.ID
    var name: String
    var moisture: Double
    var when: Date
    var source: MoistureSource?
    var snoozed: Date?
    var repeatWhenDue: Bool?
    var recorded = true
}

/// Слепок сада для файла.
struct GardenState: Codable {
    var owner: String
    var rooms: [Room]
    var savedAt: Date

    var log: [Watering]

    var since: Date

    /// Метка записи — своя у каждого сохранения: по ней сад узнаёт, что файл
    /// переписал кто-то другой (виджет, кнопка в уведомлении).
    var stamp: String?

    /// Поправка на время года в миг записи — виджету: настроек приложения
    /// он не видит, а сроки должен считать так же.
    var season: Double?

    /// Погода в миг записи — туда же, виджету.
    var climate: Climate?

    /// Архив: погибшие растения с журналом. Отдельно от комнат — виджет,
    /// часы и напоминания их не видят. В файлах прежних сборок пусто.
    var archive: [Archived] = []

    /// Пропущенные поливы уличных растений — в записи растения. Не больше
    /// `Garden.skipKeep`; в файлах прежних сборок пусто.
    var skips: [Outdoor.Skip] = []

    init(owner: String, rooms: [Room], savedAt: Date,
         log: [Watering] = [], since: Date = Date(), stamp: String? = nil,
         season: Double? = nil, climate: Climate? = nil,
         archive: [Archived] = [], skips: [Outdoor.Skip] = []) {
        self.owner = owner
        self.rooms = rooms
        self.savedAt = savedAt
        self.log = log
        self.since = since
        self.stamp = stamp
        self.season = season
        self.climate = climate
        self.archive = archive
        self.skips = skips
    }

    /// Сад в миг `date`, если никто не польёт: приложение закрыто, а земля
    /// сохнет. Для виджета — и для самого сада после выгрузки. Поправки на
    /// время года и погоду — уже выставленные.
    func rooms(at date: Date) -> [Room] {
        var rooms = rooms
        let days = date.timeIntervalSince(savedAt) * Garden.speed / 86_400
        if days > 0 { Garden.dry(&rooms, days: days) }
        return rooms
    }

    /// Журнала и даты в файлах прежних сборок нет, а синтезированный разбор
    /// на отсутствующий ключ падает — сад начался бы заново.
    init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        owner = try box.decode(String.self, forKey: .owner)
        rooms = try box.decode([Room].self, forKey: .rooms)
        savedAt = try box.decode(Date.self, forKey: .savedAt)
        log = try box.decodeIfPresent([Watering].self, forKey: .log) ?? []
        since = try box.decodeIfPresent(Date.self, forKey: .since) ?? savedAt
        stamp = try box.decodeIfPresent(String.self, forKey: .stamp)
        season = try box.decodeIfPresent(Double.self, forKey: .season)
        climate = try box.decodeIfPresent(Climate.self, forKey: .climate)
        archive = try box.decodeIfPresent([Archived].self, forKey: .archive)
            ?? []
        skips = try box.decodeIfPresent([Outdoor.Skip].self, forKey: .skips) ?? []
    }
}

/// Начальные данные. Первые растения в комнатах — из макета, остальные
/// досажены. Сушка подобрана под сроки макета: у Баксика 89% и 9 суток —
/// ровно 8 дней.
enum Seed {
    /// Имени у нового сада нет: приложение здоровается без имени, пока его не
    /// назвали в профиле.
    static let owner = ""

    /// Для кода и таблицы, где без имени нельзя.
    static var stranger: String { Lang.text("Садовод") }

    static func greeting(for owner: String) -> String {
        let name = owner.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? Lang.text("Добро пожаловать!")
            : Lang.format("Добро пожаловать, %@!", name)
    }

    /// Сад-пример: для «Показать пример», превью и проверок модели.
    static var state: GardenState {
        GardenState(owner: owner, rooms: rooms, savedAt: Date(),
                    log: [], since: Date())
    }

    /// Новый сад первого запуска — пустой.
    static var blank: GardenState {
        GardenState(owner: owner, rooms: [], savedAt: Date(),
                    log: [], since: Date())
    }

    /// На языке телефона: клички, комнаты и виды макета — тоже слова
    /// каталога. Раз записанный, сад дальше живёт своими словами.
    static let rooms: [Room] = [
        Room(name: Lang.text("Спальня"), plants: [
            Plant(id: "baksik", name: Lang.text("Баксик"), species: Lang.text("Тюльпан"),
                  moisture: 0.89, dryingDays: 9,
                  addedOn: DateComponents(year: 2024, month: 11, day: 2)),
            Plant(id: "pr", name: Lang.text("Пр"), species: Lang.text("Монстера"),
                  moisture: 0.14, dryingDays: 7,
                  addedOn: DateComponents(year: 2025, month: 3, day: 17)),
            Plant(id: "tapok", name: Lang.text("Тапок"), species: Lang.text("Хлорофитум"),
                  moisture: 0.62, dryingDays: 6.5,
                  addedOn: DateComponents(year: 2025, month: 5, day: 12)),
            Plant(id: "boris", name: Lang.text("Борис"), species: Lang.text("Алоэ"),
                  moisture: 0.08, dryingDays: 5,
                  addedOn: DateComponents(year: 2024, month: 9, day: 30)),
            Plant(id: "shuba", name: Lang.text("Шуба"), species: Lang.text("Папоротник"),
                  moisture: 0.45, dryingDays: 6.7,
                  addedOn: DateComponents(year: 2025, month: 7, day: 21)),
            Plant(id: "vasilisa", name: Lang.text("Василиса"), species: Lang.text("Фиалка"),
                  moisture: 0.52, dryingDays: 4.5,
                  addedOn: DateComponents(year: 2025, month: 4, day: 3)),
            Plant(id: "kompot", name: Lang.text("Компот"), species: Lang.text("Бегония"),
                  moisture: 0.27, dryingDays: 6.2,
                  addedOn: DateComponents(year: 2025, month: 5, day: 30)),
            Plant(id: "shnurok", name: Lang.text("Шнурок"), species: Lang.text("Плющ"),
                  moisture: 0.71, dryingDays: 8,
                  addedOn: DateComponents(year: 2024, month: 12, day: 14)),
        ]),
        Room(name: Lang.text("Гостиная"), plants: [
            Plant(id: "zelenik", name: Lang.text("Зеленик"), species: Lang.text("Фикус"),
                  moisture: 0.30, dryingDays: 7,
                  addedOn: DateComponents(year: 2025, month: 1, day: 9)),
            Plant(id: "gosha", name: Lang.text("Гоша"), species: Lang.text("Драцена"),
                  moisture: 0.73, dryingDays: 8.2,
                  addedOn: DateComponents(year: 2025, month: 2, day: 14)),
            Plant(id: "petrovich", name: Lang.text("Петрович"), species: Lang.text("Кактус"),
                  moisture: 0.21, dryingDays: 57,
                  addedOn: DateComponents(year: 2023, month: 8, day: 5)),
            Plant(id: "sonya", name: Lang.text("Соня"), species: Lang.text("Орхидея"),
                  moisture: 0.11, dryingDays: 9,
                  addedOn: DateComponents(year: 2025, month: 8, day: 19)),
            Plant(id: "malysh", name: Lang.text("Малыш"), species: Lang.text("Пальма"),
                  moisture: 0.64, dryingDays: 11,
                  addedOn: DateComponents(year: 2024, month: 7, day: 22)),
            Plant(id: "grusha", name: Lang.text("Груша"), species: Lang.text("Пеларгония"),
                  moisture: 0.18, dryingDays: 5.4,
                  addedOn: DateComponents(year: 2025, month: 5, day: 8)),
            Plant(id: "veter", name: Lang.text("Ветер"), species: Lang.text("Диффенбахия"),
                  moisture: 0.41, dryingDays: 7.6,
                  addedOn: DateComponents(year: 2025, month: 1, day: 26)),
        ]),
        Room(name: Lang.text("Кухня"), plants: [
            Plant(id: "murzik", name: Lang.text("Мурзик"), species: Lang.text("Монстера"),
                  moisture: 0.89, dryingDays: 9,
                  addedOn: DateComponents(year: 2024, month: 12, day: 20)),
            Plant(id: "privet", name: Lang.text("Привет"), species: Lang.text("Замиокулькас"),
                  moisture: 0.14, dryingDays: 7,
                  addedOn: DateComponents(year: 2025, month: 2, day: 4)),
            Plant(id: "lera", name: Lang.text("Лера"), species: Lang.text("Сансевиерия"),
                  moisture: 0.56, dryingDays: 9,
                  addedOn: DateComponents(year: 2025, month: 4, day: 28)),
            Plant(id: "sumka", name: Lang.text("Сумка"), species: Lang.text("Спатифиллум"),
                  moisture: 0.01, dryingDays: 6,
                  addedOn: DateComponents(year: 2025, month: 6, day: 1)),
            Plant(id: "baksik-2", name: Lang.text("Баксик"), species: Lang.text("Тюльпан"),
                  moisture: 0.89, dryingDays: 9,
                  addedOn: DateComponents(year: 2024, month: 11, day: 2)),
            Plant(id: "ukrop", name: Lang.text("Укроп"), species: Lang.text("Розмарин"),
                  moisture: 0.34, dryingDays: 5.9,
                  addedOn: DateComponents(year: 2025, month: 6, day: 7)),
            Plant(id: "baton", name: Lang.text("Батон"), species: Lang.text("Хойя"),
                  moisture: 0.67, dryingDays: 10.4,
                  addedOn: DateComponents(year: 2024, month: 10, day: 11)),
            Plant(id: "kefir", name: Lang.text("Кефир"), species: Lang.text("Толстянка"),
                  moisture: 0.05, dryingDays: 6,
                  addedOn: DateComponents(year: 2025, month: 3, day: 3)),
            Plant(id: "chesnok", name: Lang.text("Чеснок"), species: Lang.text("Базилик"),
                  moisture: 0.38, dryingDays: 3.8,
                  addedOn: DateComponents(year: 2025, month: 8, day: 2)),
            Plant(id: "banka", name: Lang.text("Банка"), species: Lang.text("Мята"),
                  moisture: 0.75, dryingDays: 4.2,
                  addedOn: DateComponents(year: 2025, month: 7, day: 14)),
            Plant(id: "sneg", name: Lang.text("Снег"), species: Lang.text("Каланхоэ"),
                  moisture: 0.09, dryingDays: 8.8,
                  addedOn: DateComponents(year: 2024, month: 10, day: 5)),
        ]),
    ]

    /// Для Siri: больше пяти имён на слух не держатся — остальные числом.
    static func dueLine(_ plants: [Plant]) -> String {
        let names = plants.map(\.name)
        switch names.count {
        case 0:
            return Lang.text("Сегодня поливать никого не нужно.")
        case 1:
            return Lang.format("Сегодня ждёт воды %@.", names[0])
        case 2 ... 5:
            return Lang.format("Сегодня ждут воды %@.", Lang.format(
                "%1$@ и %2$@", names.dropLast().joined(separator: ", "),
                names[names.count - 1]))
        default:
            return Lang.format("Сегодня ждут воды %@.", Lang.format(
                "%1$@ и ещё %2$@", names.prefix(4).joined(separator: ", "),
                Lang.format("%lld растений", names.count - 4)))
        }
    }

    /// Растения по сказанному: голосом кличку говорят в падеже — «Полей
    /// Баксика». Сравниваем по основе, без последней гласной и с запасом на
    /// окончание. Одинаковые клички находятся все — выбирать спросит Siri.
    static func spoken(_ phrase: String, in rooms: [Room]) -> [Plant] {
        let said = words(phrase)
        guard !said.isEmpty else { return [] }
        return rooms.flatMap(\.plants).filter { plant in
            let name = words(plant.name)
            return !name.isEmpty && name.allSatisfy { part in
                said.contains { heard(part, in: $0) }
            }
        }
    }

    /// «е» вместо «ё»: голос их не различает.
    private static func words(_ text: String) -> [String] {
        text.lowercased()
            .replacingOccurrences(of: "ё", with: "е")
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
    }

    private static func heard(_ part: String, in word: String) -> Bool {
        if word == part { return true }
        var stem = part
        if stem.count > 3, let last = stem.last, "аяоеиыуюйь".contains(last) {
            stem.removeLast()
        }
        return word.hasPrefix(stem) && abs(word.count - part.count) <= 2
    }

    static func search(_ query: String, in rooms: [Room]) -> [Plant] {
        let text = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !text.isEmpty else { return [] }
        return rooms.flatMap(\.plants).filter {
            $0.name.lowercased().contains(text)
                || $0.species.lowercased().contains(text)
                || ($0.note?.lowercased().contains(text) ?? false)
        }
    }
}

/// Погода, при которой уличные растения не поливают: дождь, заморозок, зима.
/// Пороги — здесь, одни на все места. Погоды нет или она старше `stale` —
/// поливаем как обычно: лучше лишний пуш, чем молчаливый пропуск.
enum Outdoor {
    /// Миллиметров за сутки — прошлые или обещанные на ближайшие сутки.
    static let rainSkip = 3.0
    /// °C: ниже — заморозок на ближайшие сутки.
    static let frost = 3.0
    /// Погоде старше стольких секунд не верим.
    static let stale: TimeInterval = 6 * 3_600

    /// Почему уличное растение сегодня не поливаем.
    enum Reason: String, Codable, Equatable, Sendable {
        case rain, frost, winter
    }

    /// Пропущенный полив — в записи растения.
    struct Skip: Codable, Equatable, Sendable {
        var plant: Plant.ID
        var day: Date
        var reason: Reason
        var millimeters: Double?
    }

}
