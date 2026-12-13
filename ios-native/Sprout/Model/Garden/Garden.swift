import Foundation
import Observation

/// Живой сад: комнаты, растения, время и файл. Влажность сохнет по часам, а
/// не по числу тактов: такт может задержаться.
@Observable
final class Garden {
    /// Во сколько раз время сада быстрее настоящего. Единица — настоящее
    /// время: «через 3 дня» на карточке — это три настоящих дня, и так же
    /// считают виджет, напоминания, Календарь и план лечения. Ускоренного
    /// режима в сборке нет; число оставлено одно — на случай показа.
    static let speed: Double = 1

    /// Один сад на приложение — ради Siri: команда исполняется и без окон,
    /// когда корня интерфейса нет, и должна поливать тот же сад, что видят
    /// экраны.
    static let shared = Garden()

    var owner: String
    var rooms: [Room]

    private(set) var log: [Watering]

    /// Архив — погибшие растения, см. `retire`. Не в комнатах: всё, что
    /// смотрит на `rooms`, архивных не видит.
    private(set) var archive: [Archived]

    /// Пропущенные поливы уличных растений, см. `Outdoor` и `skipped`.
    private(set) var skips: [Outdoor.Skip]

    /// Счётчик изменений состава сада — по нему корень пересказывает Siri
    /// клички. Следить за самими комнатами нельзя: влажность в них меняется
    /// ежесекундно.
    private(set) var roster = 0

    /// Не константа ради переноса сада с прежнего телефона.
    private(set) var since: Date

    @ObservationIgnored private var lastTick = Date()

    /// Миг последнего такта часов — планетарий досчитывает от него, чтобы
    /// планеты плыли, а не прыгали раз в секунду.
    var ticked: Date { lastTick }

    /// Где файл — см. `Store`.
    @ObservationIgnored private lazy var file: URL? = Store.garden

    /// Метка слепка, что сейчас в памяти: другая в файле — его записал
    /// виджет или кнопка в уведомлении, пока приложение спало.
    @ObservationIgnored private var written: String?

    /// После записи — виджету пора перерисоваться. Ставит приложение: модель
    /// о WidgetKit не знает.
    nonisolated(unsafe) static var saved: (() -> Void)?

    /// Первый запуск — пустой сад (`first`): выдуманные растения с
    /// выдуманными процентами в настоящий сад не попадают. Пример — по
    /// кнопке «Показать пример», см. `showSample`. Файл на диске есть — он и
    /// читается, как прежде.
    init(first: GardenState = Seed.blank) {
        let state: GardenState
        var broken = false
        var waiting = false
        switch Store.load() {
        case .main(let read), .copy(let read):
            state = read
        case .absent:
            state = first
        case .locked:
            // Файл есть, но закрыт: сад пустой и не пишется, пока телефон не
            // откроют — см. `unlock`.
            state = first
            waiting = true
        case .broken:
            // Файл не читается и отложен в сторону: сад пустой, спросим.
            state = first
            broken = true
        }
        owner = state.owner
        rooms = state.rooms
        log = state.log.sorted { $0.when < $1.when }
        archive = state.archive
        skips = state.skips
        since = state.since
        written = state.stamp
        // Время шло и пока приложение было выгружено: отсчёт — с записи.
        // Нового сада на диске нет, и его отсчёт — с запуска.
        lastTick = min(state.savedAt, Date())
        damaged = broken
        locked = waiting
    }

    /// Основной файл не читается, и сад пустой в памяти: спросить хозяина
    /// (`GardenRecovery`). Одноразово — после ответа сбрасывается, а
    /// отложенный файл на диске больше не мешает.
    private(set) var damaged = false

    /// Файл на диске есть, но закрыт (телефон заблокирован). Сад в памяти
    /// пустой, и `save` его не пишет — иначе затёр бы настоящий. Открыли
    /// телефон — `unlock` читает файл заново.
    private(set) var locked = false

    /// Не записалось: сад в памяти цел, плашка на «Сегодня» просит повторить.
    private(set) var saveFailed = false

    /// «Восстановить из копии»: копия становится садом. `false` — копия тоже
    /// не читается, и сад остаётся как был.
    @discardableResult
    func restoreCopy() -> Bool {
        guard let file, let copy = Store.copy,
              let data = try? Data(contentsOf: copy),
              let state = Store.decode(data) else { return false }
        do {
            try data.write(to: file, options: .atomic)
        } catch {
            saveFailed = true
            return false
        }
        take(state)
        saveFailed = false
        roster += 1
        damaged = false
        return true
    }

    /// «Начать заново»: пустой сад, записанный на место отложенного файла.
    func startOver() {
        damaged = false
        save()
    }

    /// Вопрос про повреждённый файл закрыт без ответа — сад пустой, как
    /// и был.
    func dismissDamage() {
        damaged = false
    }

    /// Телефон открыли: закрытый файл читаем заново. Сад из него — в память;
    /// испорченный файл уходит в карантин и приводит к вопросу о восстановлении.
    func unlock() {
        guard locked else { return }
        switch Store.load() {
        case .locked:
            return
        case .main(let read), .copy(let read):
            take(read)
            roster += 1
        case .absent:
            break
        case .broken:
            damaged = true
        }
        locked = false
    }

    /// Файл поменяли без нас — берём его. Зовётся при возвращении на экран и
    /// перед командами, которые могут прийти, пока приложение спит.
    func reload() {
        guard let state = Store.read(), locked || state.stamp != written else { return }
        if saveFailed {
            adoptWaterings(from: state)
            return
        }
        take(state)
        roster += 1
    }

    /// Сад из слепка — в память, с отметкой записи.
    private func take(_ state: GardenState) {
        // Файл прочитался — значит, открыт: дальше пишем как обычно.
        locked = false
        owner = state.owner
        rooms = state.rooms
        log = state.log.sorted { $0.when < $1.when }
        archive = state.archive
        skips = state.skips
        since = state.since
        written = state.stamp
        // Файл записан тогда-то — с того мига и сохнет.
        lastTick = min(state.savedAt, Date())
    }

    // MARK: - Время

    func advance(to now: Date = Date()) {
        let elapsed = now.timeIntervalSince(lastTick)
        lastTick = now
        guard elapsed > 0 else { return }
        Self.dry(&rooms, days: elapsed * Self.speed / 86_400)
    }

    /// Все растения теряют свою долю влаги за `days` дней сада.
    static func dry(_ rooms: inout [Room], days: Double) {
        for room in rooms.indices {
            // Под открытым небом погода чувствуется целиком, а не вполовину.
            let open = Climate.boost != 1 && Climate.outdoor(rooms[room].name)
            for plant in rooms[room].plants.indices {
                rooms[room].plants[plant].dry(
                    days: open ? days * Climate.boost : days)
            }
        }
    }

    // MARK: - Что где растёт

    /// Пустое имя — «ещё не назвался»: код с пустым именем не разберётся
    /// обратно.
    var signed: String { owner.isEmpty ? Seed.stranger : owner }

    var plantCount: Int { rooms.reduce(0) { $0 + $1.plants.count } }

    func plant(id: Plant.ID) -> Plant? {
        for room in rooms {
            if let found = room.plants.first(where: { $0.id == id }) {
                return found
            }
        }
        return nil
    }

    func roomName(of id: Plant.ID) -> String? {
        rooms.first { $0.plants.contains { $0.id == id } }?.name
    }

    func search(_ query: String) -> [Plant] { Seed.search(query, in: rooms) }

    // MARK: - Что с ними делают

    /// Защита от перелива — одна на все входы полива: экран растения,
    /// капля, уведомление, виджет, часы, Siri, живые действия, AR,
    /// планетарий, метка на горшке. Земля ещё влажная — влажность, при
    /// которой надо переспросить; пусто — поливать можно сразу.
    func wetCheck(_ id: Plant.ID) -> Double? {
        guard case .warn(let moisture)? = plant(id: id)?.wateringGuard
        else { return nil }
        return moisture
    }

    /// Отвечает, что было до полива, — для отмены, см. `unwater`. Влажную
    /// землю (`wetCheck`) без подтверждения (`anyway`) не поливает: записи
    /// нет, ответ пустой. С подтверждением полив ложится в журнал «лишним»
    /// (`Watering.extra`) — он не идёт в серию, задания, опыт и «вовремя».
    @discardableResult
    func water(_ id: Plant.ID, at moment: Date = Date(),
               receivedAt: Date? = nil, anyway: Bool = false) -> Pour? {
        guard let before = plant(id: id) else { return nil }
        guard before.wateringGuard == .allow || anyway else { return nil }
        let pour = applyWater(before, at: moment, receivedAt: receivedAt)
        save()
        return pour
    }

    /// Журнал всегда идёт по времени, в том числе после правки даты,
    /// «Полил вчера» и пришедших с задержкой событий с часов.
    private func record(_ entry: Watering) {
        let index = log.lastIndex { $0.when <= entry.when }
        log.insert(entry, at: index.map { $0 + 1 } ?? 0)
    }

    /// Сохраняет вызывающий: массовый полив попадает на диск целиком.
    private func applyWater(_ before: Plant, at moment: Date,
                            receivedAt: Date? = nil) -> Pour {
        let id = before.id
        let recorded = Twin.index(id, at: moment, in: log) == nil
        if recorded {
            record(Watering(plant: id, when: moment, left: before.moisture,
                            extra: before.wateringGuard == .allow ? nil : true))
        }
        // Пока часы были без связи, земля уже успела подсохнуть.
        let elapsed = max(0, receivedAt?.timeIntervalSince(moment) ?? 0)
        let days = elapsed * Self.speed / 86_400
        editPlant(id) {
            $0.moisture = $0.period > 0 ? max(0, 1 - days / $0.period) : 1
            $0.source = nil
            $0.snoozed = nil
            $0.repeatWhenDue = nil
        }
        return Pour(plant: id, name: before.name, moisture: before.moisture,
                    when: moment, source: before.source, snoozed: before.snoozed,
                    repeatWhenDue: before.repeatWhenDue,
                    recorded: recorded)
    }

    /// Массовый полив — «Полить всех», «Уезжаю», живое действие. Поливает
    /// ровно `MoistureStatus.pourable` — тот же набор, что показывает кнопка:
    /// с `ids` (на главной — ждущие воды) это те из них, кому пора пить
    /// (`needsWater`, без влажных и отложенных); без `ids` — весь сад, и ещё
    /// «скоро пить» (`bulk`). Прежде полив брал `bulk`, а кнопка считала по
    /// `needsWater`: у растения с коротким сроком «ноль дней» при статусе
    /// «в норме» кнопка обещала его полить и не поливала ничего.
    @discardableResult
    func waterNeeded(_ ids: [Plant.ID]? = nil,
                     at moment: Date = Date()) -> [Pour] {
        let chosen = ids.map(Set.init)
        let pours = MoistureStatus.pourable(in: rooms, soon: ids == nil)
            .filter { chosen?.contains($0.id) ?? true }
            .map { applyWater($0, at: moment) }
        if !pours.isEmpty { save() }
        return pours
    }

    /// «Отложить на день»: растение сутки не числится ждущим воды. Влажность
    /// и журнал не трогает.
    func snooze(_ id: Plant.ID, at moment: Date = Date()) {
        postpone([id], until: moment.addingTimeInterval(86_400))
    }

    /// «На час» и «На неделю» из уведомления: растения молчат до `until`.
    func postpone(_ ids: [Plant.ID], until: Date, repeatWhenDue: Bool = false) {
        changeAll(ids) {
            $0.snoozed = until
            $0.repeatWhenDue = repeatWhenDue ? true : nil
        }
    }

    /// «Не напоминать об этом растении» из уведомления.
    func setHushed(_ hushed: Bool, for ids: [Plant.ID]) {
        changeAll(ids) { $0.hushed = hushed ? true : nil }
    }

    /// Пропущенные поливы — в записи растения. Одна запись на растение и
    /// день; хранятся последние `skipKeep`.
    func skipped(_ found: [Outdoor.Skip]) {
        let fresh = found.filter { new in
            !skips.contains { $0.plant == new.plant && $0.day == new.day }
        }
        guard !fresh.isEmpty else { return }
        skips = Array((skips + fresh).suffix(Self.skipKeep))
        save()
    }

    /// Сколько пропущенных поливов помнит сад.
    static let skipKeep = 60

    /// Запись уходит из журнала, влажность — на прежнюю, за вычетом того, что
    /// земля успела высохнуть за отсчёт.
    func unwater(_ pour: Pour) {
        unwater([pour])
    }

    func unwater(_ pours: [Pour]) {
        guard !pours.isEmpty else { return }
        for pour in pours.reversed() { undoWater(pour) }
        save()
    }

    private func undoWater(_ pour: Pour) {
        let entry = Watering(plant: pour.plant, when: pour.when)
        if pour.recorded, let index = log.lastIndex(where: { $0.same(entry) }) {
            log.remove(at: index)
        }
        guard let current = plant(id: pour.plant), current.estimated,
              !log.contains(where: { $0.plant == pour.plant && $0.when > pour.when })
        else { return }
        editPlant(pour.plant) {
            $0.moisture = pour.source == .sensor ? pour.moisture
                : max(0, pour.moisture - (1 - $0.moisture))
            $0.source = pour.source
            $0.snoozed = pour.snoozed
            $0.repeatWhenDue = pour.repeatWhenDue
        }
    }

    /// Ошибочная запись из истории. Влажность — по последнему оставшемуся
    /// поливу: убрали свежий — земля суше, чем показывала.
    func forget(_ entry: Watering, now: Date = Date(),
                previousMoisture: Double? = nil) {
        guard let index = log.lastIndex(where: { $0.same(entry) })
        else { return }
        log.remove(at: index)
        // После отмены первой записи «Полил вчера» в журнале нет точки
        // отсчёта. Возвращаем значение с карточки до нажатия кнопки.
        if let previousMoisture, !log.contains(where: { $0.plant == entry.plant }),
           plant(id: entry.plant)?.estimated == true {
            editPlant(entry.plant) { $0.moisture = previousMoisture }
        } else {
            recount(entry.plant, now: now)
        }
        save()
    }

    /// Правка даты записи: не раньше девяноста дней и не в будущем. Второй
    /// полив того же растения в пределах `Twin.window` не делаем: вышли бы
    /// близнецы. Влажность — по последнему поливу. Возвращает, принята ли дата.
    @discardableResult
    func retime(_ entry: Watering, to date: Date, now: Date = Date()) -> Bool {
        guard Self.inHistory(date, now: now),
              let index = log.lastIndex(where: { $0.same(entry) })
        else { return false }
        let twin = log.indices.contains { other in
            other != index && log[other].plant == entry.plant
                && abs(log[other].when.timeIntervalSince(date)) < Twin.window
        }
        guard !twin else { return false }
        guard log[index].when != date else { return true }
        var changed = log.remove(at: index)
        changed.when = date
        changed.moved = Watering.stamp(after: changed.moved, now: now)
        record(changed)
        recount(entry.plant, now: now)
        save()
        return true
    }

    /// «Полил вчера»: запись задним числом, те же правила даты, что у
    /// `retime`. Полив в пределах `Twin.window` — тот же полив, второй записи
    /// нет. Возвращает, добавлена ли запись.
    @discardableResult
    func addPast(_ id: Plant.ID, at date: Date, now: Date = Date()) -> Bool {
        guard Self.inHistory(date, now: now), plant(id: id) != nil,
              Twin.index(id, at: date, in: log) == nil
        else { return false }
        record(Watering(plant: id, when: date))
        recount(id, now: now)
        save()
        return true
    }

    /// Окно правки журнала задним числом: девяносто дней.
    private static let history: TimeInterval = 90 * 86_400

    private static func inHistory(_ date: Date, now: Date) -> Bool {
        date <= now && date >= now.addingTimeInterval(-history)
    }

    /// Влажность по последнему поливу растения: 1 − дни/срок. Датчик, который
    /// меряет сам, не трогаем. Новая оценка влажности тоже уходит в iCloud
    /// по отметке `wet`, а время самого полива остаётся в журнале.
    private func recount(_ id: Plant.ID, now: Date) {
        guard let last = log.last(where: { $0.plant == id })?.when
        else { return }
        editPlant(id) { plant in
            let period = plant.period
            guard plant.estimated, period > 0 else { return }
            let days = now.timeIntervalSince(last) / 86_400
            plant.moisture = min(1, max(0, 1 - days / period))
        }
    }

    func score(now: Date = Date(), calendar: Calendar = .current) -> Score {
        Score.of(log, rooms: rooms, now: now, calendar: calendar)
    }

    /// Нет такой комнаты — заводим и её.
    func add(_ plant: Plant, to room: String) {
        if let index = rooms.firstIndex(where: { $0.name == room }) {
            rooms[index].plants.append(plant)
        } else {
            rooms.append(Room(name: room, plants: [plant]))
        }
        roster += 1
        save()
    }

    /// Замена, а не слияние: номера у растений случайные, и слияние поставило
    /// бы второй комплект. Поэтому экран переспрашивает.
    func restore(_ state: GardenState) {
        owner = state.owner
        rooms = state.rooms
        log = state.log.sorted { $0.when < $1.when }
        archive = state.archive
        skips = state.skips
        since = state.since
        roster += 1
        save()
    }

    /// «Показать пример» на пустом саду: комнаты и растения макета. Только
    /// пока растений нет — свой сад пример не трогает; пустые комнаты
    /// хозяина остаются после примера.
    func showSample() {
        guard plantCount == 0 else { return }
        let names = Set(Seed.rooms.map(\.name))
        rooms = Seed.rooms + rooms.filter { !names.contains($0.name) }
        roster += 1
        save()
    }

    /// Имя хозяина и день начала сада остаются: стирают сад, а не себя.
    /// Гость общего сада стереть его не может — ни с экрана, ни иначе: пункта
    /// у него нет, а здесь проверка на случай любого другого пути
    /// (`Family.mayErase`). Отвечает, стёрт ли сад.
    @discardableResult
    func erase(guest: Bool) -> Bool {
        guard !guest else { return false }
        for file in rooms.flatMap(\.plants).flatMap(\.files) {
            Shots.drop(file)
        }
        for file in archive.flatMap(\.plant.files) { Shots.drop(file) }
        rooms = []
        log = []
        archive = []
        skips = []
        roster += 1
        save()
        return true
    }

    func rename(owner name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        owner = trimmed
        save()
    }

    /// Пустое имя не сохраняем: безымянная карточка — поломка.
    func rename(_ id: Plant.ID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        change(id) { $0.name = trimmed }
        roster += 1
    }

    /// Настройки растения. Пустые кличка и вид остаются прежними, срок
    /// пересчитывает влажность — см. `Plant.retime`.
    func tune(_ id: Plant.ID, name: String, species: String,
              dryingDays: Double) {
        guard let old = plant(id: id) else { return }
        let nickname = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let kind = species.trimmingCharacters(in: .whitespacesAndNewlines)
        change(id) { plant in
            if !nickname.isEmpty { plant.name = nickname }
            if !kind.isEmpty, kind != plant.species {
                plant.species = kind
                // Черты со снимка остаются, меняется только вид модели.
                plant.plan?.preset = .of(kind)
            }
            plant.retime(dryingDays)
        }
        if !nickname.isEmpty, nickname != old.name { roster += 1 }
    }

    /// Своя модель по снимку: черты со снимка — в чертёж, зерно — номер
    /// растения, чтобы модель собиралась одинаковой. Прежний скан уходит:
    /// в силе последний выбор.
    /// Вид модели — по названию; не узнали — тот, что узнал на снимке
    /// классификатор (`kind`).
    func imagine(_ id: Plant.ID, traits: Traits, kind: Preset? = nil) {
        guard let plant = plant(id: id) else { return }
        let preset = Preset.known(plant.species) ?? kind ?? .of(plant.species)
        change(id) {
            $0.plan = Blueprint(preset: preset, traits: traits, seed: id)
            $0.scan = nil
        }
    }

    /// Скан растения — файл уже лежит в `Scans`. Чертёж по снимку уходит.
    func scanned(_ id: Plant.ID, file: String) {
        guard plant(id: id) != nil else { return }
        change(id) {
            $0.scan = file
            $0.plan = nil
        }
    }

    /// Портрет — обложка растения вместо снимка; файл уже лежит в `Shots`.
    /// Прежний портрет уходит с диска: в силе последний. Счётчик состава —
    /// ради виджета: его картинки пересобираются тем же поводом.
    func portray(_ id: Plant.ID, file: String) {
        guard let old = plant(id: id) else {
            Shots.drop(file)
            return
        }
        change(id) { $0.portrait = file }
        roster += 1
        if let gone = old.portrait, gone != file { Shots.drop(gone) }
    }

    /// «Вернуть фото»: портрет уходит и с карточки, и с диска.
    func unportray(_ id: Plant.ID) {
        guard let gone = plant(id: id)?.portrait else { return }
        change(id) { $0.portrait = nil }
        roster += 1
        Shots.drop(gone)
    }

    /// Назад к готовой модели вида.
    func unmodel(_ id: Plant.ID) {
        guard let plant = plant(id: id),
              plant.plan != nil || plant.scan != nil
        else { return }
        change(id) {
            $0.plan = nil
            $0.scan = nil
        }
    }

    /// Подкормили: счёт до следующей — заново.
    func feed(_ id: Plant.ID) {
        guard plant(id: id) != nil else { return }
        change(id) {
            var tended = $0.tending
            tended.sinceFed = 0
            $0.care = tended
        }
    }

    /// Пересадили: свежая земля кормит сама — счёт подкормки тоже заново.
    func repot(_ id: Plant.ID) {
        guard plant(id: id) != nil else { return }
        change(id) {
            var tended = $0.tending
            tended.sinceRepot = 0
            tended.sinceFed = 0
            $0.care = tended
        }
    }

    // MARK: - Датчики

    /// Привязали датчик — или отвязали, пусто.
    func link(_ id: Plant.ID, sensor: Sensor?) {
        guard plant(id: id) != nil else { return }
        change(id) {
            $0.sensor = sensor
            if sensor == nil { $0.source = nil }
        }
    }

    /// Метка шкалы датчика по последнему показанию: «сейчас сухо» или
    /// «только что полили».
    func mark(_ id: Plant.ID, dry: Bool) {
        guard var sensor = plant(id: id)?.sensor,
              let now = sensor.last?.moisture else { return }
        if dry { sensor.dry = now } else { sensor.wet = now }
        change(id) {
            $0.sensor = sensor
            $0.moisture = sensor.level(now)
            $0.source = .sensor
        }
    }

    /// Показание пришло: влажность растения — по датчику. Подскочила —
    /// значит, полили, пока приложение не смотрело: полив сам ложится в
    /// журнал, если его не записали кнопкой за последние два часа. Окно
    /// шире десяти минут `Twin`: показание читают, когда телефон рядом, и
    /// подскок замечают с опозданием.
    @discardableResult
    func sense(_ id: Plant.ID, _ reading: Reading) -> Bool {
        guard let plant = plant(id: id), var sensor = plant.sensor,
              (0...100).contains(reading.moisture),
              reading.when >= (sensor.last?.when ?? .distantPast) else {
            return false
        }
        let before = sensor.last?.moisture
        sensor.last = reading
        var poured = false
        if let before, sensor.poured(from: before, to: reading.moisture),
           Twin.index(id, at: reading.when, in: log,
                      within: 2 * 3_600) == nil {
            record(Watering(plant: id, when: reading.when,
                            left: sensor.level(before)))
            poured = true
        }
        change(id) {
            $0.sensor = sensor
            $0.moisture = sensor.level(reading.moisture)
            $0.source = .sensor
            if poured {
                $0.snoozed = nil
                $0.repeatWhenDue = nil
            }
        }
        return poured
    }

    /// Опрыскали, повернули, протёрли: счёт этого дела — заново.
    func did(_ duty: Duty, on id: Plant.ID) {
        guard plant(id: id) != nil else { return }
        change(id) {
            var tended = $0.tending
            tended.did(duty)
            $0.care = tended
        }
    }

    /// Сроки ухода из настроек растения; прошедшие дни сохраняются. Мелкий
    /// уход не передали — остаётся, как был.
    func tend(_ id: Plant.ID, feedEvery: Double?, repotEvery: Double?,
              duties: [Duty: Double?]? = nil) {
        guard let old = plant(id: id) else { return }
        var tended = old.tending
        tended.feedEvery = feedEvery
        tended.repotEvery = repotEvery
        for (duty, every) in duties ?? [:] {
            tended.set(duty, every: every)
        }
        guard tended != old.care else { return }
        change(id) { $0.care = tended }
    }

    // MARK: - Лечение

    /// Разбор снимка — прежним для следующего сравнения. Уверенный разбор
    /// заменяет прежний; неуверенный сюда не попадает.
    func noteDiagnosis(_ id: Plant.ID, _ diagnosis: Diagnosis) {
        change(id) { $0.lastDiagnosis = diagnosis }
    }

    /// Новый план лечения — вместо прежнего; снимки прежнего, которых нет в
    /// новом, уходят с диска.
    func treat(_ id: Plant.ID, _ plan: Treatment) {
        let old = plant(id: id)?.treatment?.files ?? []
        change(id) { $0.treatment = plan }
        for file in old where !plan.files.contains(file) { Shots.drop(file) }
    }

    /// Шаг плана сделан — или отметку сняли.
    func step(_ id: Plant.ID, _ step: Treatment.Step.ID, done: Bool,
              at now: Date = Date()) {
        guard var plan = plant(id: id)?.treatment else { return }
        plan.mark(step, done: done, at: now)
        change(id) { $0.treatment = plan }
    }

    /// «Вылечено».
    func cure(_ id: Plant.ID, at now: Date = Date()) {
        guard var plan = plant(id: id)?.treatment, plan.active else { return }
        plan.cure(at: now)
        change(id) { $0.treatment = plan }
    }

    /// План убрали — со снимками «до» и «после».
    func untreat(_ id: Plant.ID) {
        guard let gone = plant(id: id)?.treatment else { return }
        change(id) { $0.treatment = nil }
        for file in gone.files { Shots.drop(file) }
    }

    /// Снимок «до» или «после»; файл уже лежит в `Shots`. Прежний — с диска.
    func treatmentShot(_ id: Plant.ID, file: String, after: Bool) {
        guard var plan = plant(id: id)?.treatment else {
            Shots.drop(file)
            return
        }
        let old = after ? plan.after : plan.before
        if after { plan.after = file } else { plan.before = file }
        change(id) { $0.treatment = plan }
        if let old, old != file { Shots.drop(old) }
    }

    /// Предложение срока отклонили — это же больше не предлагать.
    func quiet(_ id: Plant.ID, _ days: Double) {
        guard plant(id: id) != nil else { return }
        change(id) { $0.quiet = days }
    }

    /// Ответ «Как земля была?» — ложится на запись полива. Срок не трогает:
    /// его меняют отдельно, по двум ответам подряд (`SoilNote.suggest`).
    func note(soil: Soil, for entry: Watering) {
        guard let index = log.lastIndex(where: { $0.same(entry) }),
              log[index].soil != soil else { return }
        log[index].soil = soil
        log[index].soilEdited = Watering.stamp(after: log[index].soilEdited,
                                              now: Date())
        save()
    }

    /// Пустая заметка — её нет.
    func note(_ id: Plant.ID, _ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let kept: String? = trimmed.isEmpty ? nil : trimmed
        guard let plant = plant(id: id), plant.note != kept else { return }
        change(id) { $0.note = kept }
    }

    /// Снимок в ленту растения; файл уже лежит в `Shots`. Лента — по дате.
    func addSnap(_ id: Plant.ID, file: String, date: Date = Date()) {
        guard plant(id: id) != nil else {
            Shots.drop(file)
            return
        }
        change(id) { item in
            item.snaps.append(Snap(date: date, file: file))
            item.snaps.sort { $0.date < $1.date }
        }
    }

    /// Снимок из ленты — и с диска.
    func removeSnap(_ id: Plant.ID, file: String) {
        guard plant(id: id)?.snaps.contains(where: { $0.file == file }) == true
        else { return }
        change(id) { item in
            item.snaps.removeAll { $0.file == file }
        }
        Shots.drop(file)
    }

    /// Заметка с датой. Пустой текст — ничего.
    func addJot(_ id: Plant.ID, text: String, date: Date = Date()) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, plant(id: id) != nil else { return }
        change(id) { item in
            item.jots.append(Jot(date: date, text: trimmed))
            item.jots.sort { $0.date < $1.date }
        }
    }

    func removeJot(_ id: Plant.ID, _ jot: Jot) {
        guard plant(id: id)?.jots.contains(jot) == true else { return }
        change(id) { item in
            item.jots.removeAll { $0 == jot }
        }
    }

    /// Растение занимает место другого, как на экране «Домой»: вперёд —
    /// встаёт за ним, назад — перед ним. Только в своей комнате.
    func move(_ id: Plant.ID, to target: Plant.ID) {
        guard id != target else { return }
        for room in rooms.indices {
            let plants = rooms[room].plants
            guard let from = plants.firstIndex(where: { $0.id == id })
            else { continue }
            guard let to = plants.firstIndex(where: { $0.id == target })
            else { return }
            let plant = rooms[room].plants.remove(at: from)
            rooms[room].plants.insert(plant, at: to)
            save()
            return
        }
    }

    /// Комната встаёт в порядке с экрана: взявшись тащить в сортировке,
    /// двигают то, что видят. Кого нет в списке — остаются в хвосте, как
    /// стояли.
    func line(_ ids: [Plant.ID]) {
        guard let first = ids.first, let room = rooms.firstIndex(where: {
            $0.plants.contains { $0.id == first }
        }) else { return }
        let plants = rooms[room].plants
        var rank: [Plant.ID: Int] = [:]
        for (place, id) in ids.enumerated() where rank[id] == nil {
            rank[id] = place
        }
        let lined = plants.enumerated().sorted { a, b in
            let x = rank[a.element.id] ?? ids.count + a.offset
            let y = rank[b.element.id] ?? ids.count + b.offset
            return x < y
        }.map(\.element)
        guard lined.map(\.id) != plants.map(\.id) else { return }
        rooms[room].plants = lined
        save()
    }

    /// Убрать, запомнив откуда. Снимок остаётся на диске — его выбрасывает
    /// тот, кто решит, что возврата не будет. Журнал не трогаем: поливы были,
    /// а вернётся растение — они снова его.
    @discardableResult
    func remove(_ id: Plant.ID) -> Removal? {
        for room in rooms.indices {
            guard let index = rooms[room].plants.firstIndex(where: {
                $0.id == id
            }) else { continue }
            let plant = rooms[room].plants.remove(at: index)
            roster += 1
            save()
            return Removal(plant: plant, room: rooms[room].name,
                           roomIndex: room, index: index)
        }
        return nil
    }

    /// Удалённое насовсем — отсчёт «Вернуть» кончился: журнал поливов
    /// уходит следом, как и обещал вопрос перед удалением. Растение успели
    /// вернуть — журнал его.
    func purge(_ id: Plant.ID) {
        guard plant(id: id) == nil, !archive.contains(where: { $0.plant.id == id }),
              log.contains(where: { $0.plant == id }) || skips.contains(where: { $0.plant == id })
        else { return }
        log.removeAll { $0.plant == id }
        skips.removeAll { $0.plant == id }
        save()
    }

    /// Комнату за отсчёт могли удалить — тогда она заводится там, где стояла.
    /// Второй раз не встаёт.
    func putBack(_ gone: Removal) {
        guard plant(id: gone.plant.id) == nil else { return }
        if let room = rooms.firstIndex(where: { $0.name == gone.room }) {
            let index = min(gone.index, rooms[room].plants.count)
            rooms[room].plants.insert(gone.plant, at: index)
        } else {
            let index = min(gone.roomIndex, rooms.count)
            rooms.insert(Room(name: gone.room, plants: [gone.plant]),
                         at: index)
        }
        roster += 1
        save()
    }

    // MARK: - Комнаты

    /// Без оглядки на регистр: «Кухня» и «кухня» читались бы одной комнатой.
    private func taken(_ name: String, except old: String? = nil) -> Bool {
        rooms.contains {
            $0.name != old
                && $0.name.compare(name, options: .caseInsensitive) == .orderedSame
        }
    }

    /// Отвечает, завелась ли: пустое и занятое имя не годятся.
    @discardableResult
    func addRoom(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !taken(trimmed) else { return false }
        rooms.append(Room(name: trimmed, plants: []))
        roster += 1
        save()
        return true
    }

    /// Отвечает, получилось ли. Имя — личность комнаты (`Room.id`); своё же
    /// имя заново — не ошибка.
    @discardableResult
    func renameRoom(_ old: String, to name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = rooms.firstIndex(where: { $0.name == old })
        else { return false }
        guard trimmed != old else { return true }
        guard !taken(trimmed, except: old) else { return false }
        rooms[index].name = trimmed
        roster += 1
        save()
        return true
    }

    /// Как список iOS: взятые встают перед местом, куда их опустили. Своими
    /// руками — `move(fromOffsets:)` приходит из SwiftUI.
    func moveRooms(from source: IndexSet, to destination: Int) {
        let moving = source.sorted().filter(rooms.indices.contains)
            .map { rooms[$0] }
        guard !moving.isEmpty else { return }
        var rest = rooms.enumerated()
            .filter { !source.contains($0.offset) }
            .map(\.element)
        let before = source.filter { $0 < destination }.count
        let at = min(max(destination - before, 0), rest.count)
        rest.insert(contentsOf: moving, at: at)
        guard rest.map(\.name) != rooms.map(\.name) else { return }
        rooms = rest
        save()
    }

    func deleteRoom(_ name: String) {
        guard let index = rooms.firstIndex(where: { $0.name == name })
        else { return }
        let gone = rooms.remove(at: index)
        roster += 1
        save()
        for file in gone.plants.flatMap(\.files) { Shots.drop(file) }
    }

    /// В конец новой комнаты: номер места там ничего не значит, а новосёла
    /// видно сразу.
    func relocate(_ id: Plant.ID, to room: String) {
        let target = room.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty, let source = rooms.firstIndex(where: { room in
            room.plants.contains { $0.id == id }
        }), rooms[source].name != target,
              let index = rooms[source].plants.firstIndex(where: { $0.id == id })
        else { return }
        // Между комнатами нет состояния «растение удалено» ни на диске,
        // ни в общей зоне iCloud.
        let plant = rooms[source].plants.remove(at: index)
        add(plant, to: target)
    }

    /// Правка ставит отметки сама (`Plant.stamp`): общий сад по ним решает,
    /// чья правка новее, а каждому методу помнить о них не нужно.
    private func change(_ id: Plant.ID, _ edit: (inout Plant) -> Void) {
        if editPlant(id, edit) { save() }
    }

    private func changeAll(_ ids: [Plant.ID], _ edit: (inout Plant) -> Void) {
        var changed = false
        for id in Set(ids) {
            if editPlant(id, edit) { changed = true }
        }
        if changed { save() }
    }

    @discardableResult
    private func editPlant(_ id: Plant.ID, _ edit: (inout Plant) -> Void) -> Bool {
        for room in rooms.indices {
            if let index = rooms[room].plants.firstIndex(where: { $0.id == id }) {
                let before = rooms[room].plants[index]
                edit(&rooms[room].plants[index])
                rooms[room].plants[index].stamp(since: before)
                return true
            }
        }
        return false
    }

    /// Сад из iCloud: семья полила, переименовала, добавила — см. `Family`.
    /// Сменился состав, клички или обложки — пересказываем Siri и виджету.
    ///
    /// Сад приходит целиком (`whole`) — с архивными растениями в их
    /// комнатах; они уходят в архив, вернувшиеся из архива — в комнаты.
    /// Комната, в которой были одни архивные и которой здесь нет, не
    /// заводится.
    func adopt(rooms: [Room], log: [Watering], recast: Bool) {
        let split = Self.split(rooms, living: self.rooms)
        if split.archive.map(\.plant.id) != archive.map(\.plant.id) {
            roster += 1
        }
        self.rooms = split.rooms
        self.archive = split.archive
        self.log = log.sorted { $0.when < $1.when }
        if recast { roster += 1 }
        save()
    }

    // MARK: - Архив

    /// «Растение погибло — в архив»: уходит из комнат, журнал остаётся.
    /// Серия от этого не рвётся — архивных в ней нет.
    func retire(_ id: Plant.ID, at moment: Date = Date()) {
        for room in rooms.indices {
            guard let index = rooms[room].plants.firstIndex(where: {
                $0.id == id
            }) else { continue }
            var plant = rooms[room].plants.remove(at: index)
            let before = plant
            plant.archived = moment
            plant.stamp(since: before, at: moment)
            archive.append(Archived(plant: plant, room: rooms[room].name,
                                    key: rooms[room].key))
            roster += 1
            save()
            return
        }
    }

    /// «Вернуть из архива» — в свою комнату, а её нет — заводится заново.
    func revive(_ id: Plant.ID, at moment: Date = Date()) {
        guard let index = archive.firstIndex(where: { $0.plant.id == id })
        else { return }
        let entry = archive.remove(at: index)
        var plant = entry.plant
        let before = plant
        plant.archived = nil
        plant.stamp(since: before, at: moment)
        if let room = rooms.firstIndex(where: {
            entry.key != nil ? $0.key == entry.key : $0.name == entry.room
        }) ?? rooms.firstIndex(where: { $0.name == entry.room }) {
            rooms[room].plants.append(plant)
        } else {
            rooms.append(Room(name: entry.room, plants: [plant],
                              key: entry.key))
        }
        roster += 1
        save()
    }

    /// Сад целиком — с архивными в их комнатах: так его видит общий сад
    /// (`Family`), запись растения едет с отметкой архива.
    var whole: [Room] { Self.join(rooms, archive) }

    static func join(_ rooms: [Room], _ archive: [Archived]) -> [Room] {
        var rooms = rooms
        for entry in archive {
            if let room = rooms.firstIndex(where: {
                entry.key != nil ? $0.key == entry.key : $0.name == entry.room
            }) ?? rooms.firstIndex(where: { $0.name == entry.room }) {
                rooms[room].plants.append(entry.plant)
            } else {
                rooms.append(Room(name: entry.room, plants: [entry.plant],
                                  key: entry.key))
            }
        }
        return rooms
    }

    /// Обратно: архивные — из комнат в архив. Комната с одними архивными,
    /// которой нет среди живых (`living`), не остаётся пустой комнатой.
    static func split(_ whole: [Room], living: [Room])
        -> (rooms: [Room], archive: [Archived]) {
        var rooms: [Room] = []
        var archive: [Archived] = []
        for room in whole {
            var kept = room
            kept.plants = room.plants.filter { $0.archived == nil }
            for plant in room.plants where plant.archived != nil {
                archive.append(Archived(plant: plant, room: room.name,
                                        key: room.key))
            }
            let known = living.contains {
                room.key != nil ? $0.key == room.key : $0.name == room.name
            }
            if kept.plants.isEmpty, !room.plants.isEmpty, !known { continue }
            rooms.append(kept)
        }
        return (rooms, archive)
    }

    // MARK: - Просрочено

    /// Подпись срока с просрочкой: «Просрочено 3 дн · Можно полить сейчас»
    /// — тем же статусом «сухо», без вспышек. Не просрочено — обычная
    /// подпись (`nextWateringText`).
    func wateringLabel(_ plant: Plant, now: Date = Date()) -> String {
        let last = log.last { $0.plant == plant.id }?.when
        let late = MoistureStatus.overdue(last: last, period: plant.period,
                                          now: now)
        guard late > 0, plant.status == .urgent else {
            return plant.nextWateringText
        }
        return Lang.format("Просрочено %lld дн · Можно полить сейчас", late)
    }

    // MARK: - Файл

    var state: GardenState {
        GardenState(owner: owner, rooms: rooms, savedAt: Date(),
                    log: log, since: since, stamp: written,
                    season: Season.stretch, climate: Climate.current,
                    archive: archive, skips: skips)
    }

    /// Файл писал кто-то другой (виджет, кнопка в уведомлении): его поливы —
    /// в журнал, растения, которых они касались, — пересчитать, как в `addPast`.
    /// Иначе наш `save` перепишет файл без них.
    private func adoptWaterings(from disk: GardenState) {
        guard disk.stamp != written else { return }
        let merged = Twin.merge(log, disk: disk.log)
        guard !merged.added.isEmpty else { return }
        log = merged.log
        for id in Set(merged.added.map(\.plant)) {
            recount(id, now: Date())
        }
    }

    /// На действиях хозяина и при уходе в фон, но не на каждом такте часов.
    func save() {
        // Закрытый файл не пишем: пустой сад затёр бы настоящий.
        guard let file, !locked, !damaged else { return }
        let previous = try? Data(contentsOf: file)
        guard previous != nil || !FileManager.default.fileExists(atPath: file.path) else {
            saveFailed = true
            return
        }
        let disk = previous.flatMap(Store.decode)
        if let disk { adoptWaterings(from: disk) }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            var snapshot = state
            snapshot.stamp = UUID().uuidString
            // Прежний хороший файл — в копию, раньше, чем его заменим.
            if disk != nil, let previous, let copy = Store.copy {
                try previous.write(to: copy, options: .atomic)
            }
            try encoder.encode(snapshot).write(to: file, options: .atomic)
            written = snapshot.stamp
            saveFailed = false
            Self.saved?()
        } catch {
            // Не сохранились — не повод падать: сад в памяти цел, плашка
            // на «Сегодня» попросит повторить.
            saveFailed = true
        }
    }
}
