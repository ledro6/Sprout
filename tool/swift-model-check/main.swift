import Foundation

var failed = 0
func check(_ got: String, _ want: String, _ what: String) {
    if got == want { print("  ✓ \(what)") }
    else { print("  ✗ \(what): получили «\(got)», ждали «\(want)»"); failed += 1 }
}
func check(_ got: Bool, _ what: String) {
    if got { print("  ✓ \(what)") }
    else { print("  ✗ \(what)"); failed += 1 }
}
/// До сотых — чтобы не спорить с последним битом.
func round2(_ value: Double) -> String {
    String(format: "%.2f", (value * 100).rounded() / 100)
}
func plant(moisture: Double, dryingDays: Double = 7) -> Plant {
    Plant(id: "x", name: "x", species: "x", moisture: moisture,
          dryingDays: dryingDays,
          addedOn: DateComponents(year: 2024, month: 1, day: 1))
}
func plantNamed(_ name: String, moisture: Double,
                dryingDays: Double) -> Plant {
    Plant(id: name, name: name, species: "x", moisture: moisture,
          dryingDays: dryingDays,
          addedOn: DateComponents(year: 2024, month: 1, day: 1))
}

/// Каталог строк — так, как его прочитал бы телефон: без него русские
/// формы числа («1 день», «2 дня») не проверить. Формы выбираются по CLDR —
/// здесь только для языков, которые проверяются.
struct Catalog {
    let strings: [String: [String: Any]]

    init(_ path: String) {
        let data = (try? Data(contentsOf: URL(fileURLWithPath: path))) ?? Data()
        let json = (try? JSONSerialization.jsonObject(with: data))
            as? [String: Any]
        strings = json?["strings"] as? [String: [String: Any]] ?? [:]
    }

    static func form(_ lang: String, _ n: Int) -> String {
        switch lang {
        case "ru", "uk":
            if n % 10 == 1 && n % 100 != 11 { return "one" }
            if (2 ... 4).contains(n % 10) && !(12 ... 14).contains(n % 100) {
                return "few"
            }
            return "many"
        case "pl":
            if n == 1 { return "one" }
            if (2 ... 4).contains(n % 10) && !(12 ... 14).contains(n % 100) {
                return "few"
            }
            return "many"
        case "cs", "sk":
            if n == 1 { return "one" }
            return (2 ... 4).contains(n) ? "few" : "other"
        case "ar":
            switch n % 100 {
            case _ where n == 0: return "zero"
            case _ where n == 1: return "one"
            case _ where n == 2: return "two"
            case 3 ... 10: return "few"
            case 11 ... 99: return "many"
            default: return "other"
            }
        case "ja", "zh-Hans", "zh-Hant", "ko", "th", "vi", "id", "ms":
            return "other"
        default:
            return n == 1 ? "one" : "other"
        }
    }

    func resolve(_ key: String, _ values: [Lang.Value], lang: String) -> String {
        let local = (strings[key]?["localizations"] as? [String: Any])?[lang]
            as? [String: Any]
        var pattern = key
        if let unit = local?["stringUnit"] as? [String: Any],
           let value = unit["value"] as? String {
            pattern = value
        } else if let plural = (local?["variations"] as? [String: Any])?["plural"]
                    as? [String: Any] {
            let number = values.lazy.compactMap { value -> Int? in
                if case .whole(let n) = value { return n }
                return nil
            }.first ?? 0
            let pick = plural[Catalog.form(lang, number)] ?? plural["other"]
            if let unit = (pick as? [String: Any])?["stringUnit"] as? [String: Any],
               let value = unit["value"] as? String {
                pattern = value
            }
        }
        return Lang.fill(pattern, values)
    }
}

let shipped = Catalog("ios-native/Sprout/Localizable.xcstrings")
check(!shipped.strings.isEmpty && shipped.strings.values.allSatisfy { entry in
    guard let local = entry["localizations"] as? [String: Any] else { return false }
    return local["en"] != nil && Set(local.keys).isSubset(of: ["ru", "en"])
}, "в приложении есть все английские переводы и только языки выпуска")
let catalog = Catalog(CommandLine.arguments.dropFirst().first ?? "ios-native/Sprout/Localizable.xcstrings")
check(!catalog.strings.isEmpty, "каталог строк прочитан")
var language = "ru"
Lang.locale = Locale(identifier: "ru")
Lang.resolve = { catalog.resolve($0, $1, lang: language) }

print("склонение дней:")
// Срок у влажного растения: 0.9 × срок — дни; без датчика — «примерно».
func label(_ d: Int, estimated: Bool = false) -> String {
    MoistureStatus.nextWatering(moisture: 0.9, period: Double(d) / 0.9,
                                estimated: estimated)
}
check(label(2),  "Полив через 2 дня",   "2 дня")
check(label(5),  "Полив через 5 дней",  "5 дней")
check(label(11), "Полив через 11 дней", "11 дней")
check(label(21), "Полив через 21 день", "21 день")
check(label(22), "Полив через 22 дня",  "22 дня")
check(label(1),  "Полив через 1 день",  "1 день")
check(label(5, estimated: true), "Полив примерно через 5 дней",
      "посчитано, а не измерено — «примерно»")
// Кольцо влажности для VoiceOver — одна фраза со склонением процентов.
check(MoistureStatus.spoken(moisture: 0.89, period: 9, estimated: false),
      "Влажность 89 процентов, измерено датчиком, полив через 8 дней",
      "кольцо влажности: датчик")
check(MoistureStatus.spoken(moisture: 0.51, period: 10, estimated: true),
      "Влажность 51 процент, по расчёту, полив примерно через 5 дней",
      "кольцо влажности: расчёт, «51 процент»")
check(MoistureStatus.spoken(moisture: 0.1, period: 10, estimated: true),
      "Влажность 10 процентов, по расчёту, полить сегодня",
      "кольцо влажности: сухо — сегодня")

print("данные из макета:")
let bedroom = Seed.rooms[0]
check(bedroom.name, "Спальня", "первая комната")
check("\(bedroom.plants.count)", "8", "растений в спальне")
check(bedroom.plants[0].moistureLabel, "≈89%", "влажность Баксика — посчитанная, «≈»")
check(bedroom.plants[0].addedLabel, "Добавлен 02.11.2024", "дата добавления")
check(bedroom.plants[0].wateringLabel, "Полив примерно через 8 дней",
      "у Баксика 89% при сушке за 9 суток дают 8 дней")
check("\(Seed.rooms[1].plants.count)", "7", "растений в гостиной")
check("\(Seed.rooms[2].plants.count)", "11", "растений на кухне")

print("пороги тревоги:")
func thirst(_ m: Double) -> String { "\(plant(moisture: m).thirst)" }
check(thirst(1.00), "calm",  "100% — спокойно")
check(thirst(0.41), "calm",  "41% — ещё спокойно")
check(thirst(0.40), "calm",  "40% — порог, тревоги ещё нет")
check(thirst(0.39), "warn",  "39% — оранжевая")
check(thirst(0.21), "warn",  "21% — ещё оранжевая")
check(thirst(0.20), "warn",  "20% — порог, ещё оранжевая")
check(thirst(0.19), "alarm", "19% — уже красная")
check(thirst(0.00), "alarm", "0% — красная")

print("сила тревоги растёт с каждым процентом:")
func alarm(_ m: Double) -> String { round2(plant(moisture: m).alarm) }
check(alarm(0.50), "0.00", "50% — тревоги нет")
check(alarm(0.40), "0.00", "40% — ноль на пороге")
check(alarm(0.30), "0.25", "30% — четверть силы")
check(alarm(0.20), "0.50", "20% — половина, ровно там, где меняется цвет")
check(alarm(0.10), "0.75", "10% — три четверти")
check(alarm(0.00), "1.00", "0% — полная")

var previous = -1.0
var monotone = true
var step = 40
while step >= 0 {
    let value = plant(moisture: Double(step) / 100).alarm
    if value <= previous { monotone = false }
    previous = value
    step -= 1
}
check(monotone, "каждый процент вниз делает тень ярче предыдущего")
check(abs(plant(moisture: 0.20).alarm - plant(moisture: 0.201).alarm) < 0.01,
      "на переходе в красное яркость не прыгает — меняется только цвет")

print("у каждого растения свой темп:")
var fern = plant(moisture: 1, dryingDays: 7)
var cactus = plant(moisture: 1, dryingDays: 57)
fern.dry(days: 1)
cactus.dry(days: 1)
check(round2(fern.moisture), "0.86", "папоротник за сутки теряет седьмую часть")
check(round2(cactus.moisture), "0.98", "кактус за те же сутки — почти ничего")
check(fern.moisture < cactus.moisture, "темп у них разный")

var dry = plant(moisture: 0.05, dryingDays: 7)
dry.dry(days: 100)
check(round2(dry.moisture), "0.00", "ниже нуля влажность не уходит")

print("часы сада:")
let garden = Garden(first: Seed.state)
garden.rooms = Seed.rooms
let start = Date()
// Ровно сутки сада — сколько бы ни длились они на часах.
garden.advance(to: start)
garden.advance(to: start.addingTimeInterval(86_400 / Garden.speed))
let baksik = garden.plant(id: "baksik")!
check(round2(baksik.moisture), "0.78", "за сутки Баксик потерял девятую часть")

print("полив:")
check(garden.water("baksik") == nil, "78 % — влажно: без подтверждения не поливается")
garden.water("baksik", anyway: true)
check(round2(garden.plant(id: "baksik")!.moisture), "1.00", "полив наполняет до краёв")
check("\(garden.plant(id: "baksik")!.thirst)", "calm", "и снимает тревогу")
check(garden.plant(id: "baksik")!.wateringLabel, "Полив примерно через 9 дней",
      "срок пересчитался сам")

print("переименование и удаление:")
garden.rename("baksik", to: "  Барсик  ")
check(garden.plant(id: "baksik")!.name, "Барсик", "имя обрезается по краям")
garden.rename("baksik", to: "   ")
check(garden.plant(id: "baksik")!.name, "Барсик", "пустое имя не сохраняется")
garden.remove("baksik")
check(garden.plant(id: "baksik") == nil, "удалённое растение исчезает")
check("\(garden.rooms[0].plants.count)", "7", "и уходит из своей комнаты")

print("перестановка в комнате:")
func lineup(_ room: Int) -> [String] { garden.rooms[room].plants.map(\.id) }
let lined = lineup(0)
let (p1, p2, p3, p4) = (lined[0], lined[1], lined[2], lined[3])
garden.move(p1, to: p3)
check(lineup(0)[0 ..< 4] == [p2, p3, p1, p4][...],
      "вперёд — встаёт за тем, над кем держат, сосед отступает назад")
garden.move(p1, to: p2)
check(lineup(0)[0 ..< 4] == [p1, p2, p3, p4][...],
      "назад — встаёт перед ним, и порядок вернулся")
garden.move(p4, to: p1)
check(lineup(0)[0 ..< 4] == [p4, p1, p2, p3][...],
      "с конца в начало — остальные сдвинулись на одно")
check(lineup(0).count == lined.count && Set(lineup(0)) == Set(lined),
      "никто не потерялся и не задвоился")
let kitchenLine = lineup(2)
garden.move(p1, to: kitchenLine[0])
check(lineup(0)[0 ..< 4] == [p4, p1, p2, p3][...]
      && lineup(2) == kitchenLine, "в чужую комнату не переносит")
garden.move(p1, to: p1)
check(lineup(0)[0 ..< 4] == [p4, p1, p2, p3][...],
      "на своё же место — ничего не меняется")
garden.move("никого-нет", to: p1)
check(lineup(0)[0 ..< 4] == [p4, p1, p2, p3][...],
      "чужой номер ничего не трогает")
let seen = Array(lineup(0).reversed())
garden.line(seen)
check(lineup(0) == seen, "порядок с экрана становится ручным")
garden.line([seen[2], seen[0]])
check(lineup(0) == [seen[2], seen[0], seen[1]] + seen[3...],
      "неназванные встают в хвост, как стояли")
garden.line(["никого-нет"])
check(lineup(0) == [seen[2], seen[0], seen[1]] + seen[3...],
      "чужой номер порядок не трогает")
garden.line(Array(lineup(0).reversed()))
garden.line(seen)
let shuffled = lineup(0)
// Через слепок: на Linux папка документов не идёт за подменённым HOME.
let lineupFile = try! JSONEncoder().encode(garden.state)
let lineupBack = try! JSONDecoder().decode(GardenState.self, from: lineupFile)
check(lineupBack.rooms[0].plants.map(\.id) == shuffled,
      "порядок ложится в файл сада и читается обратно")

print("поиск по всей квартире:")
check("\(Seed.search("лера", in: Seed.rooms).count)", "1", "«лера» находит одно")
check("\(Seed.search("баксик", in: Seed.rooms).count)", "2", "«баксик» находит два")
check("\(Seed.search("монстера", in: Seed.rooms).count)", "2", "ищет и по виду")
check(Seed.search("дачник", in: [
    Room(name: "Дом", plants: []),
    Room(name: "Веранда", plants: [plantNamed("Дачник", moisture: 0.5,
                                              dryingDays: 7)], dacha: true),
]).map(\.id) == ["Дачник"], "поиск идёт и по комнатам дачи")
check("\(Seed.search("   ", in: Seed.rooms).count)", "0", "пустой запрос ничего не возвращает")

print("настройки: значения по умолчанию и границы:")
let keys = ["theme", "patternKinds", "patternShapes", "reminders",
            "remindThreshold", "patternTint", "waveTint", "patternHue",
            "waveHue", "ownHues", "ownPatternHues", "ownWaveHues",
            "ownAvatarHues", "avatarTint", "avatarHue", "statsOrder", "statsHidden", "weather", "climate",
            "hushedHaptics", "hapticStrength", "stillPattern", "stiffShapes",
            "plantLook", "plantOrder", "mutedSounds", "toured",
            "walkedScreens", "launches", "avatarShot", "plainPattern",
            "hiddenPattern",
            "batterySaver"]
let store = UserDefaults.standard
for key in keys { store.removeObject(forKey: key) }
let fresh = Settings(store: store)
check("\(fresh.theme)", "system", "тема по умолчанию — за системой")
check("\(fresh.look)", "grid", "растения по умолчанию плиткой — как в макете")
check("\(fresh.order)", "thirsty", "порядок по умолчанию — «Сначала сухие»")
store.set("manual", forKey: "plantOrder")
check("\(Settings(store: store).order)", "manual",
      "выбранный порядок (вручную) сохраняется")
store.removeObject(forKey: "plantOrder")
check("\(fresh.chosen)", "[0, 1]", "в узоре росток и капля — узор макета")
check(fresh.patternHue == .preset(.green), "узор по умолчанию зелёный — цвет макета")
check(fresh.waveHue == .preset(.blue), "волна по умолчанию синяя")
check(HueLayer.allCases.allSatisfy { fresh.own($0).isEmpty },
      "своих цветов по умолчанию нет")
check(fresh.avatarHue == .avatar, "кружок хозяина по умолчанию — своего цвета")
check(fresh.reminders == false, "напоминания по умолчанию выключены")
check(fresh.pattern, "узор на фоне по умолчанию есть")
fresh.pattern = false
check(!Settings(store: store).pattern, "убранный узор помнится")
fresh.pattern = true
check(fresh.saver == false,
      "бережный режим по умолчанию — только при энергосбережении и нагреве")
fresh.saver = true
check(Settings(store: store).saver, "бережный режим запоминается")
fresh.saver = false
check(fresh.haptics, "отклик в руке по умолчанию включён")
check(round2(fresh.hapticStrength), "1.00", "и на полную силу")
check(fresh.sounds, "звуки по умолчанию включены")
check(fresh.parallax, "узор по умолчанию едет за наклоном")
check(fresh.sway, "и фигурки по умолчанию расходятся")
check(fresh.toured == false, "знакомство по умолчанию ещё не показано")
check(!fresh.seen(.stats), "подсказки экранов по умолчанию не показаны")
check(fresh.avatarShot == nil, "фото хозяина по умолчанию нет — кружок с буквой")
check(fresh.seasonalPattern, "узор по времени года по умолчанию включён")
fresh.seasonalPattern = false
check(!Settings(store: store).seasonalPattern, "выключенный узор времени года записан")
fresh.seasonalPattern = true
fresh.launched()
check(fresh.firstRun, "первый запуск — первый")
check(Settings(store: store).launches == 1, "счётчик запусков записан")
let second = Settings(store: store)
second.launched()
check(!second.firstRun, "второй запуск — уже не первый")
store.removeObject(forKey: "launches")
store.set(true, forKey: "toured")
let veteran = Settings(store: store)
veteran.launched()
check(!veteran.firstRun,
      "сад с прошлых сборок: знакомство было — и запуск уже не первый")
store.removeObject(forKey: "toured")
store.removeObject(forKey: "launches")

print("фигурки узора включаются по одной:")
fresh.toggle(shape: 2)
check("\(fresh.chosen)", "[0, 1, 2]", "цветок добавился к двум прежним")
fresh.toggle(shape: 0)
check("\(fresh.chosen)", "[1, 2]", "росток убрался — узор и без него живёт")
fresh.toggle(shape: 1)
check("\(fresh.chosen)", "[2]", "остался один цветок")
fresh.toggle(shape: 2)
check("\(fresh.chosen)", "[2]", "последнюю выключить нельзя: пустого фона не бывает")
fresh.toggle(shape: 9)
check("\(fresh.chosen)", "[2]", "несуществующая фигурка ничего не меняет")

print("настройки переживают запуск:")
fresh.theme = .dark
fresh.look = .list
fresh.order = .thirsty
fresh.toggle(shape: 3)
fresh.reminders = true
fresh.patternHue = .preset(.rose)
fresh.waveHue = .preset(.amber)
fresh.toured = true
fresh.avatarShot = "me.jpg"
fresh.mark(.stats)
fresh.mark(.plant)
let reopened = Settings(store: store)
check("\(reopened.theme)", "dark", "тема прочиталась обратно")
check("\(reopened.look)", "list", "и вид списком")
check("\(reopened.order)", "thirsty", "и порядок «сначала сухие»")
check("\(reopened.chosen)", "[2, 3]", "и набор фигурок")
check(reopened.reminders, "и переключатель напоминаний")
check(reopened.patternHue == .preset(.rose), "и цвет узора")
check(reopened.waveHue == .preset(.amber), "и цвет волны")
check(reopened.toured, "и то, что знакомство уже было")
check(reopened.avatarShot == "me.jpg", "и фото хозяина")
check(reopened.seen(.stats) && reopened.seen(.plant) && !reopened.seen(.add),
      "и какие подсказки уже показаны")
reopened.rewalk()
check(!Settings(store: store).seen(.stats), "«показать снова» забывает все")
fresh.parallax = false
fresh.sway = false
fresh.sounds = false
let stilled = Settings(store: store)
check(stilled.parallax == false, "выключенный параллакс прочитался обратно")
check(stilled.sway == false, "и выключенный разъезд")
check(stilled.sounds == false, "и выключенные звуки")
fresh.parallax = true
fresh.sway = true
fresh.sounds = true
check(Settings(store: store).parallax, "и включённый обратно тоже")
fresh.hapticStrength = 0.35
check(round2(Settings(store: store).hapticStrength), "0.35",
      "сила отклика прочиталась обратно")
fresh.hapticStrength = 0
check(Settings(store: store).haptics == false, "ноль — отклика нет")
store.removeObject(forKey: "hapticStrength")
store.set(true, forKey: "hushedHaptics")
check(round2(Settings(store: store).hapticStrength), "0.00",
      "выключенный прежним переключателем отклик не включается сам")
store.removeObject(forKey: "hushedHaptics")
check(round2(Settings(store: store).hapticStrength), "1.00",
      "без обеих настроек — полная сила")
store.set(3.5, forKey: "hapticStrength")
check(round2(Settings(store: store).hapticStrength), "1.00",
      "сила из файла не выходит за единицу")
store.removeObject(forKey: "hapticStrength")

print("свои цвета:")
do {
    let keys = ["patternTint", "waveTint", "patternHue", "waveHue", "ownHues",
                "ownPatternHues", "ownWaveHues", "ownAvatarHues",
                "avatarTint", "avatarHue"]
    for key in keys { store.removeObject(forKey: key) }
    store.set(Tint.rose.rawValue, forKey: "patternTint")
    store.set(Tint.amber.rawValue, forKey: "waveTint")
    let old = Settings(store: store)
    check(old.patternHue == .preset(.rose) && old.waveHue == .preset(.amber),
          "цвета прежней сборки переехали как были")
    let berry = Channels(160, 30, 90)
    check(old.add(own: berry, to: .pattern), "свой цвет встал в ряд узора")
    check(old.own(.wave).isEmpty && old.own(.avatar).isEmpty,
          "в ряд волны и кружка он не попал — ряды свои")
    check(!old.add(own: Channels(160.4, 29.8, 90.3), to: .pattern),
          "тот же цвет дважды — одним кружком")
    check(old.add(own: berry, to: .wave), "в ряд волны его кладут отдельно")
    old.patternHue = .own(berry)
    old.waveHue = .own(berry)
    let again = Settings(store: store)
    check(again.own(.pattern).count == 1 && again.own(.wave).count == 1
          && again.patternHue == .own(berry),
          "свои цвета и выбор переживают запуск")
    for step in 1 ..< Hue.ownLimit {
        again.add(own: Channels(Double(step) * 20, 100, 50), to: .pattern)
    }
    check(again.own(.pattern).count == Hue.ownLimit
          && !again.add(own: Channels(1, 2, 3), to: .pattern),
          "своих цветов — не больше одиннадцати")
    again.remove(own: berry, from: .pattern)
    check(again.own(.pattern).count == Hue.ownLimit - 1
          && again.patternHue == .pattern && again.waveHue == .own(berry)
          && again.own(.wave).count == 1,
          "убрали цвет из узора — узор вернулся к своему, волна не тронута")
    again.remove(own: berry, from: .wave)
    check(again.waveHue == .wave && again.own(.wave).isEmpty,
          "убрали из волны — и волна вернулась к своей")
    // Прежняя сборка: общий ряд и готовый цвет кружка номером.
    for key in keys { store.removeObject(forKey: key) }
    store.set(try? JSONEncoder().encode([berry]), forKey: "ownHues")
    store.set(Tint.rose.rawValue, forKey: "avatarTint")
    let moved = Settings(store: store)
    check(moved.own(.pattern) == [berry] && moved.own(.wave) == [berry]
          && moved.own(.avatar).isEmpty,
          "общие свои цвета прежней сборки достались и узору, и волне")
    check(moved.avatarHue == .preset(.rose), "цвет кружка переехал как был")
    moved.add(own: berry, to: .avatar)
    moved.avatarHue = .own(berry)
    moved.remove(own: berry, from: .avatar)
    check(moved.avatarHue == .avatar && moved.patternHue == .pattern,
          "убрали свой цвет кружка — кружок вернулся к своему")
    let light = Hue.own(Channels(250, 245, 200))
    check(Hue.brightness(light.vivid) <= Hue.vividCeiling + 0.0001,
          "слишком светлый свой цвет притемнён — волна видна")
    let dark = Hue.own(Channels(20, 40, 90))
    check(abs(Hue.brightness(dark.pale) - Hue.paleness) < 0.002
          && abs(Hue.brightness(light.pale) - Hue.paleness) < 0.002,
          "бледная ипостась своего — той же светлоты, что у готовых")
    check(Hue.brightness(dark.vivid) < Hue.brightness(dark.pale),
          "насыщенная своего темнее бледной")
    check(Hue.preset(.green).shade == Shade(.green), "готовый цвет — как был")
    for key in keys { store.removeObject(forKey: key) }
}

print("погода в настройках:")
do {
    let keys = ["weather", "climate"]
    for key in keys { store.removeObject(forKey: key) }
    let fresh = Settings(store: store)
    check(!fresh.weather && fresh.climate == nil,
          "погода по умолчанию выключена — место без спроса не берём")
    fresh.weather = true
    fresh.climate = Climate(temperature: 27.5, humidity: 0.4,
                            symbol: "sun.max", taken: Date(timeIntervalSince1970: 1))
    let again = Settings(store: store)
    check(again.weather && again.climate?.temperature == 27.5
          && again.climate?.symbol == "sun.max",
          "погода и её снимок переживают запуск")
    for key in keys { store.removeObject(forKey: key) }
}

print("блоки статистики:")
do {
    let keys = ["statsOrder", "statsHidden"]
    for key in keys { store.removeObject(forKey: key) }
    let board = Settings(store: store)
    check(board.statsShown == [.now, .forecast, .aim, .summary, .waterings,
                               .habits, .rooms, .orrery],
          "по умолчанию: Сад сегодня → Ближайшие поливы → Полив вовремя → "
              + "Главное → Поливы → Когда вы поливаете → Комнаты → Планетарий")
    check(board.statsHidden == [.calendar, .records, .plants],
          "календарь, рекорды и растения — по выбору")
    check(!board.statsShown.contains(.recap),
          "«Итоги года» в списке не стоят — встают сами")
    board.show(.plants)
    board.show(.records)
    board.show(.calendar)
    board.move(.plants, before: .now)
    check(board.statsShown.prefix(2) == [.plants, .now],
          "растения подняли наверх — встали перед «Сейчас»")
    board.move(.now, before: .aim)
    let aim = board.statsShown.firstIndex(of: .aim)!
    check(board.statsShown[aim - 1] == .now || board.statsShown[aim + 1] == .now,
          "тащили вниз — встал рядом с целью")
    check(board.statsShown[board.statsShown.firstIndex(of: .now)! - 1] == .aim,
          "сверху вниз — после цели, как в списках iOS")
    board.hide(.records)
    board.hide(.orrery)
    check(!board.statsShown.contains(.records)
          && board.statsShown.count == StatsBlock.allCases.count - 3,
          "убранные не видны")
    let reopened = Settings(store: store)
    check(reopened.statsHidden == [.records, .orrery]
          && reopened.statsShown == board.statsShown,
          "порядок и убранные переживают запуск")
    let pair = Array(reopened.statsShown.prefix(2))
    reopened.swap(pair[0], with: pair[1])
    check(Array(reopened.statsShown.prefix(2)) == [pair[1], pair[0]],
          "перетаскивание в списке — соседи меняются местами")
    reopened.show(.records)
    check(reopened.statsShown.last == .records
          && !reopened.statsHidden.contains(.records),
          "вернули — встал в конец")
    check(StatsBlock.order([.rooms, .rooms, .now]).count == StatsBlock.allCases.count
          && StatsBlock.order([.rooms, .now]).prefix(2) == [.rooms, .now],
          "сохранённый порядок — без повторов, новые блоки — в конце")
    for key in keys { store.removeObject(forKey: key) }
}

print("оттенки:")
check("\(Tint.allCases.count)", "11", "одиннадцать оттенков на выбор")
check(Set(Tint.allCases.map(\.title)).count == Tint.allCases.count,
      "названия не повторяются")
check(Set(Tint.allCases.map(\.pale)).count == Tint.allCases.count,
      "бледные ипостаси не повторяются")
check(Set(Tint.allCases.map(\.vivid)).count == Tint.allCases.count,
      "насыщенные тоже")
// Бледные — на одной светлоте (по формуле для sRGB): смена цвета не должна
// менять заметность узора.
func brightness(_ c: Channels) -> Double {
    (0.2126 * c.red + 0.7152 * c.green + 0.0722 * c.blue) / 255
}
let pales = Tint.allCases.map { brightness($0.pale) }
let spread = pales.max()! - pales.min()!
check(spread <= 0.01,
      "бледные ипостаси одной светлоты — разброс \(round2(spread))")
check(Tint.allCases.allSatisfy { brightness($0.vivid) < brightness($0.pale) },
      "насыщенная ипостась всегда темнее бледной")
// Насыщенная должна быть насыщенной: размах каналов у серого — ноль.
func chroma(_ c: Channels) -> Double {
    max(c.red, c.green, c.blue) - min(c.red, c.green, c.blue)
}
let dullest = Tint.allCases.min { chroma($0.vivid) < chroma($1.vivid) }!
check(Tint.allCases.allSatisfy { chroma($0.vivid) >= 150 },
      "самая тусклая насыщенная — \(dullest.title), размах "
      + "\(Int(chroma(dullest.vivid)))")
check("\(Tint(rawValue: 99) == nil)", "true", "мусор в ключе оттенком не станет")

print("смесь оттенков — ею идёт плавная смена цвета:")
let rose = Shade(.rose), amber = Shade(.amber)
check(Shade.mix(rose, amber, 0) == rose, "в начале перехода — прежний целиком")
check(Shade.mix(rose, amber, 1) == amber, "в конце — новый целиком")
check(Shade.mix(rose, amber, -5) == rose, "доля ниже нуля не откатывает дальше")
check(Shade.mix(rose, amber, 5) == amber, "и выше единицы не забегает")
let half = Shade.mix(rose, amber, 0.5)
check("\(half.pale.red) \(half.pale.green) \(half.pale.blue)",
      "255.0 231.5 222.0", "на середине — середина, канал за каналом")
// Ипостаси смешиваются каждая со своей — иначе середина перехода уходила бы в
// серый.
check(half.pale == Channels.mix(rose.pale, amber.pale, 0.5),
      "бледная смешивается с бледной")
check(half.vivid == Channels.mix(rose.vivid, amber.vivid, 0.5),
      "насыщенная с насыщенной")
check(Shade(.rose) != Shade(.amber), "разные оттенки дают разные смеси")

print("прежняя настройка «сколько фигурок» переносится в набор:")
for key in keys { store.removeObject(forKey: key) }
store.set(3, forKey: "patternKinds")
check("\(Settings(store: store).chosen)", "[0, 1, 2]",
      "«три» стали первыми тремя, а не сбросом на умолчание")
store.set(99, forKey: "patternKinds")
check("\(Settings(store: store).chosen)", "[0, 1]",
      "мусор в старом ключе — берём умолчание")

print("раскладка узора: одинаковые не стоят рядом:")
// Все раскладки запуска и вся округа каждой; хватает правого и нижнего
// соседа.
var clashes = 0
var arrangements: [Int: Set<[Int]>] = [:]
for count in 1...4 {
    var seen = Set<[Int]>()
    for twistX in 0 ..< 64 {
        for twistY in 0 ..< 64 {
            for start in 0 ..< 64 {
                let weave = Weave(count: count, twistX: twistX,
                                  twistY: twistY, start: start)
                seen.insert([weave.stepX, weave.stepY, weave.shift])
                guard count > 1 else { continue }
                for row in -3...3 {
                    for node in -6...6 {
                        let here = weave.index(column: node / 2, slot: node % 2,
                                               row: row, of: count)
                        let right = weave.index(column: (node + 1) / 2,
                                                slot: (node + 1) % 2,
                                                row: row, of: count)
                        let below = weave.index(column: node / 2, slot: node % 2,
                                                row: row + 1, of: count)
                        if here == right || here == below { clashes += 1 }
                    }
                }
            }
        }
    }
    arrangements[count] = seen
}
check("\(clashes)", "0", "ни в одной раскладке нет двух одинаковых рядом")
check("\(arrangements[1]!.count)", "1", "при одной фигурке раскладка одна")
check("\(arrangements[2]!.count)", "2",
      "при двух — две: у шахматной доски других расцветок не бывает")
check("\(arrangements[3]!.count)", "12", "при трёх — двенадцать")
check("\(arrangements[4]!.count)", "16", "при четырёх — шестнадцать")

let alone = Weave()
check("\(alone.index(column: 3, slot: 1, row: 2, of: 1))", "0",
      "одна фигурка стоит везде, что бы ни спросили")

print("шаг раскладки взаимно прост с числом фигурок:")
func divisor(_ a: Int, _ b: Int) -> Int { b == 0 ? a : divisor(b, a % b) }
for count in 2...4 {
    let steps = Set(arrangements[count]!.flatMap { [$0[0], $0[1]] })
    check(steps.allSatisfy { divisor($0, count) == 1 },
          "при \(count) фигурках шаг обходит все, а не через одну")
}

print("журнал поливов и статистика:")
var clock = Calendar(identifier: .gregorian)
clock.timeZone = TimeZone(identifier: "UTC")!
let noon = clock.date(from: DateComponents(year: 2026, month: 9, day: 18,
                                           hour: 12))!
func day(_ back: Int, _ hour: Int = 10) -> Date {
    clock.date(byAdding: .day, value: -back,
               to: clock.date(bySettingHour: hour, minute: 0, second: 0,
                              of: noon)!)!
}
func note(_ plant: String, _ back: Int) -> Watering {
    Watering(plant: plant, when: day(back))
}

let plot = [
    Room(name: "Спальня", plants: [plantNamed("Баксик", moisture: 1, dryingDays: 9),
                                   plantNamed("Борис", moisture: 1, dryingDays: 5)]),
    Room(name: "Кухня", plants: [plantNamed("Мурзик", moisture: 1, dryingDays: 7)]),
]
let journal = [note("Баксик", 0), note("Баксик", 0), note("Борис", 0),
               note("Мурзик", 1), note("Баксик", 2),
               note("Борис", 9), note("Борис", 20)]
let score = Score.of(journal, rooms: plot, now: noon, calendar: clock)
check("\(score.total)", "7", "всего поливов — весь журнал")
check("\(score.today)", "3", "сегодня — только сегодняшние")
check("\(score.week)", "5", "за неделю — шесть дней назад и ближе")
check("\(score.days.count)", "14", "в ряду для графика ровно две недели")
check(score.days.first!.day < score.days.last!.day, "ряд идёт от старого к новому")
check("\(score.days.last!.count)", "3", "последний день ряда — сегодня")
check("\(score.days.map(\.count).filter { $0 == 0 }.count)", "10",
      "пустые дни в ряду есть: поливали в четыре дня из четырнадцати")

print("череда дней:")
check("\(score.streak)", "3", "сегодня, вчера и позавчера — это три подряд")
let withGap = [note("Баксик", 0), note("Баксик", 2), note("Баксик", 3)]
check("\(Score.of(withGap, rooms: plot, now: noon, calendar: clock).streak)",
      "1", "вчерашний пропуск обрывает: в череде только сегодня")
let inARow = [note("Баксик", 0), note("Баксик", 1), note("Баксик", 2)]
check("\(Score.of(inARow, rooms: plot, now: noon, calendar: clock).streak)", "3",
      "три дня подряд — череда в три")
let sinceYesterday = [note("Баксик", 1), note("Баксик", 2)]
check("\(Score.of(sinceYesterday, rooms: plot, now: noon, calendar: clock).streak)",
      "2", "сегодня ещё не полили — череда жива, день не кончился")
let stale = [note("Баксик", 2), note("Баксик", 3)]
check("\(Score.of(stale, rooms: plot, now: noon, calendar: clock).streak)", "0",
      "пропустили вчера целиком — череда оборвана")
check("\(Score.of([], rooms: plot, now: noon, calendar: clock).streak)", "0",
      "в пустом журнале череды нет")
let twoRuns = [note("Баксик", 10), note("Баксик", 11), note("Баксик", 12),
               note("Баксик", 13), note("Баксик", 0)]
check("\(Score.of(twoRuns, rooms: plot, now: noon, calendar: clock).best)", "4",
      "самая длинная череда — из прошлого, не из сегодняшнего дня")

print("кого поливали чаще:")
check("\(score.plants.map(\.name))", "[\"Баксик\", \"Борис\", \"Мурзик\"]",
      "растения от большего к меньшему")
check("\(score.plants.map(\.count))", "[3, 3, 1]", "и с их числами")
check("\(score.rooms.map(\.name))", "[\"Спальня\", \"Кухня\"]",
      "комнаты тоже")
check("\(score.rooms.map(\.count))", "[6, 1]", "сумма по растениям комнаты")
let quiet = Score.of([note("Баксик", 0)], rooms: plot, now: noon, calendar: clock)
check("\(quiet.plants.count)", "1", "кого ни разу не полили, в списке нет")
check("\(quiet.rooms.count)", "1", "и пустых комнат тоже")

print("сад ведёт журнал:")
let plot2 = Garden(first: Seed.state)
let before = plot2.log.count
plot2.water("pr", anyway: true)
check("\(plot2.log.count - before)", "1", "полив добавил запись")
check(plot2.log.last!.plant, "pr", "и записал, кого")
check("\(plot2.score().total)", "\(plot2.log.count)", "статистика считает весь журнал")

print("сад принимает новые растения:")
let rooms0 = plot2.rooms.count
let bed0 = plot2.rooms[0].plants.count
plot2.add(Plant.new(name: "Ёжик", species: "Кактус", dryingDays: 30),
          to: plot2.rooms[0].name)
check("\(plot2.rooms[0].plants.count - bed0)", "1", "растение встало в комнату")
plot2.add(Plant.new(name: "Пыль", species: "Фикус", dryingDays: 7),
          to: "Кабинет")
check("\(plot2.rooms.count - rooms0)", "1", "незнакомая комната заводится сама")
check(plot2.rooms.last!.name, "Кабинет", "и с тем именем, что дали")
check(Plant.new(name: "А", species: "Б", dryingDays: 1).id
      != Plant.new(name: "А", species: "Б", dryingDays: 1).id,
      "у двух одинаковых с виду растений номера разные")

print("хозяин переименовывается:")
plot2.rename(owner: "  Тёма  ")
check(plot2.owner, "Тёма", "имя обрезается по краям")
plot2.rename(owner: "   ")
check(plot2.owner, "Тёма", "пустое не сохраняется")

print("сад, записанный прежней сборкой, читается:")
let old = """
{"owner":"Святослав","savedAt":760000000,"rooms":[{"name":"Спальня","plants":[
{"id":"x","name":"Икс","species":"Игрек","moisture":0.5,"dryingDays":7,
"addedOn":{"year":2024,"month":1,"day":1},"photo":"monstera"}]}]}
"""
let decoder = JSONDecoder()
if let revived = try? decoder.decode(GardenState.self,
                                     from: Data(old.utf8)) {
    check(revived.owner, "Святослав", "хозяин на месте")
    check("\(revived.rooms[0].plants.count)", "1", "растения на месте")
    check("\(revived.log.count)", "0", "журнала не было — он пуст, а не падение")
    check(revived.since == revived.savedAt, "дату сада берём от записи")
} else {
    check(false, "старый сад разобрался")
}

print("фронт перехода: очередь по узору:")
let canvas = CGSize(width: 400, height: 800)
func turn(_ front: Front, _ x: Double, _ y: Double) -> Double {
    front.turn(at: CGPoint(x: x, y: y), over: canvas)
}
let corner = Front.point(CGPoint(x: 0, y: 0))
check(round2(turn(corner, 0, 0)), "0.00", "из угла: сам угол идёт первым")
check(round2(turn(corner, 900, 0)), "1.00",
      "на мерке фронта — ровно единица")
check(round2(turn(corner, 2000, 0)), "1.00", "дальше мерки — всё та же")
// Мерка общая: круг из середины и из угла идут с одной скоростью.
let middle = Front.point(CGPoint(x: 200, y: 400))
check(round2(turn(middle, 200, 400)), "0.00", "из середины: середина первой")
check(round2(turn(middle, 200 + 450, 400)), "0.50",
      "полмерки в сторону — половина черёда")
check(round2(turn(corner, 450, 0)), "0.50",
      "и из угла ровно столько же: скорость одна")

// Обратная волна: дальние первыми, точка нажатия последней; мерка — до
// дальнего угла холста.
let inward = Front.collapse(CGPoint(x: 200, y: 400))
check(round2(turn(inward, 200, 400)), "1.00",
      "обратная: точка нажатия идёт последней — волна в неё садится")
check(round2(turn(inward, 0, 0)), "0.00",
      "а самый дальний угол холста — ровно первым, без задержки")
var late = 0
for spot in [CGPoint(x: 0, y: 0), CGPoint(x: 200, y: 400),
             CGPoint(x: 400, y: 800), CGPoint(x: 399, y: 1)] {
    let back = Front.collapse(spot)
    // У каждого холста есть фигурка, трогающаяся в ноль.
    var first = 1.0
    for x in stride(from: 0.0, through: 400, by: 10) {
        for y in stride(from: 0.0, through: 800, by: 10) {
            first = min(first, turn(back, x, y))
        }
    }
    if first > 1e-6 { late += 1 }
}
check("\(late)", "0", "откуда ни нажми, волна трогается сразу")

let up = Front.sweep(-Double.pi / 2)
check(turn(up, 200, 800) < turn(up, 200, 0),
      "полосой вверх: низ раньше верха — угол говорит, куда фронт идёт")
check(round2(turn(up, 200, 800)), "0.00", "дальняя кромка ровно на нуле")
check(round2(turn(up, 200, 0)), "1.00", "ближняя ровно на единице")

// Черёд всегда остаётся долей 0…1.
var outside = 0
for front in [corner, middle, inward, up,
              Front.point(CGPoint(x: -300, y: 900))] {
    for x in stride(from: -200.0, through: 600, by: 25) {
        for y in stride(from: -200.0, through: 1000, by: 25) {
            let value = turn(front, x, y)
            if value < 0 || value > 1 || value.isNaN { outside += 1 }
        }
    }
}
check("\(outside)", "0", "черёд нигде не выходит за 0…1, даже за краем холста")

print("кутерьма от тряски:")
func look(_ elapsed: Double, _ turn: Double) -> (Int, Double) {
    let seen = Frolic(elapsed: elapsed).look(turn: turn)
    return (seen.state, (seen.scale * 1000).rounded() / 1000)
}
check("\(look(0, 0).0)", "0", "в самом начале узор ещё обычный")
check("\(look(0, 0).1)", "1.0", "и в полный размер")
check("\(look(-1, 0).0)", "0", "до начала — тоже")
check("\(look(Frolic.beat, 1).0)", "0", "дальняя в этот миг ещё не тронулась")
check("\(look(Frolic.beat, 0).0)", "1", "а ближняя уже в первом беспорядке")
check(look(Frolic.beat * 0.5, 0).1 < 0.05,
      "к середине такта фигурка сжата почти в ноль")
check(look(Frolic.beat * 0.25, 0).1 > 0.8,
      "в первой четверти ещё почти целая — сквозь ноль она проскакивает")
check("\(look(Frolic.beat * 0.75, 0).0)", "1",
      "после нуля растёт уже следующим состоянием")

// Кончается тем же узором, с которого началась.
check("\(look(Frolic.seconds, 0).0)", "\(Frolic.beats)",
      "у ближней последнее состояние — обычный узор")
check("\(look(Frolic.seconds, 1).0)", "\(Frolic.beats)",
      "и у дальней тоже, она успевает")
check("\(look(Frolic.seconds, 1).1)", "1.0", "и в полный размер")
check(!Frolic.chaotic(0) && !Frolic.chaotic(Frolic.beats),
      "первое и последнее состояния — не беспорядок")
check(Frolic.chaotic(1) && Frolic.chaotic(Frolic.beats - 1),
      "а всё, что между ними, — беспорядок")

var wild = 0
for tick in stride(from: -0.5, through: Frolic.seconds + 1, by: 0.01) {
    for turn in stride(from: 0.0, through: 1.0, by: 0.05) {
        let seen = Frolic(elapsed: tick).look(turn: turn)
        if seen.scale < -1e-9 || seen.scale > 1 + 1e-9 || seen.scale.isNaN {
            wild += 1
        }
        if seen.state < 0 || seen.state > Frolic.beats { wild += 1 }
    }
}
check("\(wild)", "0", "размер и состояние нигде не выходят за свои границы")
check(Frolic.seconds > 4.5 && Frolic.seconds < 5.5,
      "вся кутерьма укладывается примерно в пять секунд")

print("что искали раньше:")
let searches = UserDefaults(suiteName: "check.recents")!
searches.removePersistentDomain(forName: "check.recents")
let recent = Recents(store: searches)
check("\(recent.queries.count)", "0", "на чистом месте искали ещё ничего")
recent.remember("Баксик")
recent.remember("Сумка")
check(recent.queries.joined(separator: ", "), "Сумка, Баксик",
      "свежий запрос идёт первым")
recent.remember("баксик")
check(recent.queries.joined(separator: ", "), "баксик, Сумка",
      "повтор не заводит второй строки, а всплывает наверх")
recent.remember("  Ко  ")
check(recent.queries.first ?? "—", "Ко", "пробелы по краям обрезаются")
recent.remember("к")
check(recent.queries.first ?? "—", "Ко", "запрос в одну букву не запоминается")
recent.remember("   ")
check(recent.queries.first ?? "—", "Ко", "и пустой тоже")
for name in ["Борис", "Тапок", "Шуба", "Соня", "Гоша"] { recent.remember(name) }
check("\(recent.queries.count)", "\(Recents.keep)",
      "список не растёт дальше отведённого")
check(recent.queries.first ?? "—", "Гоша", "и обрезается снизу, а не сверху")
check(Recents(store: searches).queries.count == Recents.keep,
      "список пережил перезапуск")
recent.forget("гоша")
check(recent.queries.contains { $0 == "Гоша" } == false,
      "забытый запрос уходит, и регистр ему не помеха")
recent.clear()
check("\(recent.queries.count)", "0", "и всё сразу тоже забывается")
searches.removePersistentDomain(forName: "check.recents")

print("отклик в руке:")
for (name, pulse) in Pulse.all {
    check(pulse.valid, "рисунок «\(name)» движок примет")
}

// Полив — капли: удар и россыпь тычков, каждый раз новая.
let drops = Rain.drops(over: 2.4, seed: 7)
check(drops.count > 15 && drops.count < 60,
      "за волну в руку уходит не один тычок, а десятки (\(drops.count))")
check(drops.first?.at == 0 && (drops.first?.strength ?? 0) >= 0.85,
      "начинается сильным ударом")
check(drops.allSatisfy { $0.strength >= Pulse.faintest && $0.strength <= 1
    && $0.edge >= 0 && $0.edge <= 1 },
      "все капли в силах и резкости, которые движок покажет")
check(zip(drops, drops.dropFirst()).allSatisfy {
    $1.at - $0.at >= Rain.closest - 1e-9 },
      "идут по времени вперёд и не сливаются")
check(drops.allSatisfy { $0.at <= 2.4 + 1e-9 },
      "и ни одна не выпадает за отведённое время")
check(Rain.drops(over: 2.4, seed: 7) == drops,
      "то же зерно — тот же рисунок: его можно проверить")
var alike = 0
for seed in 1 ... 20 as ClosedRange<UInt64> {
    let other = Rain.drops(over: 2.4, seed: seed &* 7919)
    if other.map(\.at) == drops.map(\.at) { alike += 1 }
}
check("\(alike)", "0", "а другое зерно — другие капли: полив всегда разный")
let gaps = zip(drops, drops.dropFirst()).map { $1.at - $0.at }
let meanGap = gaps.reduce(0, +) / Double(gaps.count)
let spreadGap = sqrt(gaps.map { ($0 - meanGap) * ($0 - meanGap) }
    .reduce(0, +) / Double(gaps.count))
check(spreadGap / meanGap > 0.25, "промежутки неровные — это капли, а не дробь")
check(Set(drops.map { Int($0.edge * 10) }).count >= 5,
      "и резкость у капель разная")
func meanForce(_ taps: [Tap]) -> Double {
    taps.map(\.strength).reduce(0, +) / Double(max(taps.count, 1))
}
let earlyDrops = drops.filter { $0.at > 0 && $0.at < 0.8 }
let lateDrops = drops.filter { $0.at > 1.6 }
check(meanForce(earlyDrops) > meanForce(lateDrops) * 1.5,
      "к концу волны капли слабеют")
check(Rain.drops(over: 0, seed: 1).isEmpty, "на нулевом времени капель нет")

for (name, taps) in Knock.all {
    check(!taps.isEmpty && taps.first?.at == 0
          && zip(taps, taps.dropFirst()).allSatisfy { $0.at < $1.at }
          && taps.allSatisfy { $0.strength > 0 && $0.strength <= 1
              && $0.edge >= 0 && $0.edge <= 1 },
          "короткий отклик «\(name)» движок примет")
}
check(Knock.done.last!.strength > Knock.done.first!.strength,
      "«готово» — слабый и сильный, как системный успех")

print("сила отклика:")
check(round2(Pulse.scaled(0.8, by: 0)), "0.00", "на нуле отклика нет")
check(stride(from: 0.05, through: 1, by: 0.05).allSatisfy {
    Pulse.scaled($0, by: 1) >= $0 },
      "на полной силе каждый тычок не слабее задуманного")
check(Pulse.scaled(0.3, by: 1) - 0.3 > Pulse.scaled(0.9, by: 1) - 0.9,
      "слабые подтягиваются сильнее сильных")
check(Pulse.scaled(0.5, by: 0.4) < Pulse.scaled(0.5, by: 0.8),
      "ползунок больше — отклик сильнее")
check(Pulse.scaled(1, by: 1) <= 1 && Pulse.scaled(3, by: 7) <= 1
      && Pulse.scaled(-1, by: 1) == 0,
      "и никогда не выходит за 0…1")

let rise = Pulse.sprout
let seeds = rise.taps(over: 1.1)
check(seeds.count > 8, "за всходы в руку уходит с десяток тычков")
check(rise.strength(at: 0.55) > rise.strength(at: 0),
      "всходы набирают силу к середине")
check(rise.strength(at: 1) < rise.strength(at: 0.55),
      "и садятся к концу")
check("\(rise.strike)", "0.0",
      "без удара в начале: всходы ничем не вызваны, вздрагивать не с чего")
check("\(rise.hum)", "0.0", "и без гула — в руке только дробь")
check(rise.finish > 0, "зато с мягким хлопком, когда узор встал")

let sprouting = Pulse.bloom
check(sprouting.strength(at: 1) > sprouting.strength(at: 0),
      "посадка набирает силу")
check(sprouting.finish > 0.9, "и кончается хлопком")

let romp = Pulse.frenzy
check("\(romp.envelope.count)", "\(Frolic.beats * 2 + 1)",
      "у кутерьмы по паре точек на такт и одна на хвост")
var bumps: [Double] = []
for beat in 0 ..< Frolic.beats {
    let middle = (Double(beat) + 0.4) / Double(Frolic.beats + 1)
    bumps.append(romp.strength(at: middle))
}
check(zip(bumps, bumps.dropFirst()).allSatisfy { $0 < $1 },
      "каждый следующий бугор сильнее прежнего")
check(round2(romp.strength(at: 1)), "0.00",
      "а под конец, когда узор садится на место, отклик стихает")
let firstBump = 0.4 / Double(Frolic.beats + 1) * Frolic.seconds
check(round2(firstBump), round2(Frolic.beat * 0.4),
      "первый бугор приходится на первый такт")

var outOfRange = 0
for (_, pulse) in Pulse.all {
    for step in stride(from: -0.5, through: 1.5, by: 0.01) {
        let value = pulse.strength(at: step)
        if value < 0 || value > 1 || value.isNaN { outOfRange += 1 }
    }
    for span in [0.2, 0.55, 1.1, 2.4, 5.0] {
        let row = pulse.taps(over: span)
        if row.contains(where: { $0.at < 0 || $0.at > span + 1e-9
            || $0.strength < 0 || $0.strength > 1 }) { outOfRange += 1 }
    }
}
check("\(outOfRange)", "0", "сила и время тычков нигде не выходят за края")
check(Pulse.sprout.taps(over: 0).isEmpty, "на нулевом времени тычков нет")

// Негодный рисунок проверка обязана отвергнуть.
func bad(_ pulse: Pulse) -> Bool { !pulse.valid }
check(bad(Pulse(rate: 13, envelope: [Moment(0, 0.5)])),
      "одна точка — не огибающая")
check(bad(Pulse(rate: 13, envelope: [Moment(0, 0.5), Moment(0.6, 0.2)])),
      "огибающая обязана дойти до конца")
check(bad(Pulse(rate: 13, envelope: [Moment(0.2, 0.5), Moment(1, 0.2)])),
      "и начаться в начале")
check(bad(Pulse(rate: 13, envelope: [Moment(0, 0.5), Moment(0.7, 0.2),
                                     Moment(0.3, 0.9), Moment(1, 0)])),
      "и идти только вперёд")
check(bad(Pulse(rate: 13, strike: 1.4,
                envelope: [Moment(0, 0.5), Moment(1, 0)])),
      "сила больше единицы движку не годится")
check(bad(Pulse(rate: 13, envelope: [Moment(0, -0.2), Moment(1, 0)])),
      "и отрицательная тоже")
check(bad(Pulse(rate: 0, envelope: [Moment(0, 0.5), Moment(1, 0)])),
      "ряд без частоты — не ряд")
check(bad(Pulse(rate: 200, envelope: [Moment(0, 0.5), Moment(1, 0)])),
      "а двести тычков в секунду — уже не тычки")

print("кадр из снимка:")
let wide = CGSize(width: 4000, height: 3000)
let tall = CGSize(width: 3000, height: 4000)
let pane = 350.0

let centred = Crop.of(image: wide, window: pane, scale: 1, offset: .zero)
check(round2(centred.side), "3000.00", "из широкого берётся квадрат по высоте")
check(round2(centred.x), "500.00", "и стоит он ровно посередине")
check(round2(centred.y), "0.00", "по высоте резать нечего")
let upright = Crop.of(image: tall, window: pane, scale: 1, offset: .zero)
check(round2(upright.side), "3000.00", "из высокого — по ширине")
check(round2(upright.y), "500.00", "и тоже посередине")

let closer = Crop.of(image: wide, window: pane, scale: 2, offset: .zero)
check(round2(closer.side), "1500.00", "вдвое ближе — вдвое меньше кадр")
check(round2(closer.x), "1250.00", "и он всё так же посередине")

// Сдвиг двигает кадр в обратную сторону: тянут сам снимок.
let moved = Crop.of(image: wide, window: pane, scale: 1,
                    offset: CGSize(width: 100, height: 0))
check(moved.x < centred.x, "потянули снимок вправо — кадр ушёл влево")

let shoved = Crop.of(image: wide, window: pane, scale: 1,
                     offset: CGSize(width: 99_999, height: 99_999))
check(round2(shoved.x), "0.00", "как ни тяни, кадр упирается в край снимка")
check(shoved.inside(wide), "и остаётся внутри")
let pinned = Crop.of(image: tall, window: pane, scale: 1,
                     offset: CGSize(width: 0, height: -99_999))
check(round2(pinned.y + pinned.side), "4000.00", "с другой стороны — тоже")

check(round2(Crop.slack(image: wide, window: pane, scale: 1).height), "0.00",
      "у широкого снимка по высоте люфта нет")
check(Crop.slack(image: wide, window: pane, scale: 1).width > 0,
      "а по ширине есть")
check(Crop.slack(image: wide, window: pane, scale: 2).height > 0,
      "стоит увеличить — появляется и по высоте")

// Кадр всегда внутри снимка и квадратный.
var escaped = 0
for size in [wide, tall, CGSize(width: 1200, height: 1200),
             CGSize(width: 800, height: 60)] {
    for zoom in [0.2, 1.0, 1.7, 4.0, 9.0] {
        for dx in stride(from: -900.0, through: 900, by: 75) {
            for dy in stride(from: -900.0, through: 900, by: 75) {
                let crop = Crop.of(image: size, window: pane, scale: zoom,
                                   offset: CGSize(width: dx, height: dy))
                if !crop.inside(size) || crop.side <= 0 || crop.side.isNaN {
                    escaped += 1
                }
            }
        }
    }
}
check("\(escaped)", "0", "кадр нигде не вылезает за снимок")

// Меньше единицы снимок не закрыл бы окно, больше предела — рассыпался бы.
let tooFar = Crop.of(image: wide, window: pane, scale: 0.1, offset: .zero)
check(round2(tooFar.side), "3000.00", "уменьшить меньше «враспор» нельзя")
let tooClose = Crop.of(image: wide, window: pane, scale: 99, offset: .zero)
let deepest = Crop.of(image: wide, window: pane, scale: Crop.deepest,
                      offset: .zero)
check(round2(tooClose.side), round2(deepest.side),
      "и приблизить дальше предела тоже")

print("как приложение здоровается:")
check(Seed.greeting(for: "Святослав"), "Добро пожаловать, Святослав!",
      "назвавшегося встречаем по имени")
check(Seed.greeting(for: ""), "Добро пожаловать!",
      "а неназвавшегося — просто так, без хвоста из запятой")
check(Seed.greeting(for: "   "), "Добро пожаловать!",
      "пробелы именем не считаются")
check(Seed.greeting(for: "  Аня  "), "Добро пожаловать, Аня!",
      "а по краям обрезаются")
check(Seed.owner.isEmpty,
      "у нового сада имени нет: макетное «Святослав» встречало бы всех")

let nameless = Garden(first: Seed.state)
check(nameless.owner.isEmpty, "сад заводится безымянным")
check(nameless.signed, Seed.stranger, "но подписаться ему есть чем")
// Код с пустым именем обратно не разберётся.
let anon = Rival.mine(owner: nameless.signed, score: Score(), plants: 0)
check(Rival.read(anon.code)?.name ?? "—", Seed.stranger,
      "код неназвавшегося разбирается обратно")
let broken = Rival.mine(owner: "", score: Score(), plants: 0)
check(Rival.read(broken.code) == nil,
      "а с пустым именем — нет, потому подпись и нужна")

print("срок напоминания:")
func delay(_ moisture: Double, _ dryingDays: Double = 7) -> String {
    guard let seconds = Reminder.delay(
        for: plant(moisture: moisture, dryingDays: dryingDays))
    else { return "никогда" }
    return round2(seconds)
}
// Время сада — настоящее: 0.3 от семи суток — 2.1 настоящих суток.
check(Garden.speed == 1, "сад идёт в настоящем времени, без ускорения")
func real(days: Double) -> String { round2(days * 86_400 / Garden.speed) }
check(delay(0.50), real(days: 2.1),
      "с 50% до 20% при недельной сушке — 2.1 суток сада")
check(delay(0.50, 14), real(days: 4.2),
      "вдвое медленнее сохнет — вдвое дольше ждать")
check(delay(0.20), "0.00", "ровно на пороге — уже пора")
check(delay(0.05), "0.00", "ниже порога — тем более")
check(delay(0.50, 0), "никогда", "без скорости сушки срока нет")
// Короткий срок: ноль дней наступает раньше 20 % — при 0.5 / 2 = 25 %.
check(delay(0.50, 2), real(days: 0.5),
      "у двухдневного — до нуля дней, а не до 20 %")
check(delay(0.24, 2), "0.00", "ноль дней при 24 % — уже пора")

print("кого будить первым:")
let thirsty = [
    Room(name: "Комната", plants: [
        plantNamed("Тихоня", moisture: 0.9, dryingDays: 7),
        plantNamed("Борис", moisture: 0.25, dryingDays: 5),
        plantNamed("Сумка", moisture: 0.05, dryingDays: 6),
        plantNamed("Кефир", moisture: 0.1, dryingDays: 6),
    ]),
]
let due = Reminder.next(in: thirsty)!
check(due.plant.name, "Сумка", "первой — та, что уже суше всех")
check("\(due.others)", "1", "и с ней ещё одна такая же")
check(round2(due.after), "15.00", "срок не раньше, чем через четверть минуты")
check(Reminder.text(for: due), "«Сумка» и ещё 1 растение просят воды",
      "строка уведомления с соседями")

let single = Reminder.next(in: [Room(name: "Комната", plants: [
    plantNamed("Борис", moisture: 0.5, dryingDays: 5),
])])!
check(single.plant.name, "Борис", "в одиночку — он один и есть")
check("\(single.others)", "0", "соседей нет")
check(round2(single.after), real(days: 1.5),
      "0.3 от пяти суток — полтора дня сада")
check(Reminder.text(for: single), "«Борис» просит воды", "строка про одного")

check(Reminder.next(in: []) == nil,
      "в пустой квартире будить некого")
check(due.ids.count == 2 && due.ids.contains("Сумка") && due.ids.contains("Кефир"),
      "кнопка «Полил» польёт всех, кому к этому мигу сухо")

var fed = plantNamed("Фиалка", moisture: 1, dryingDays: 5)
fed.care = Care(feedEvery: 14, sinceFed: 10, repotEvery: 365, sinceRepot: 300)
var potted = plantNamed("Кактус", moisture: 1, dryingDays: 30)
potted.care = Care(feedEvery: 30, sinceFed: 0, repotEvery: 730, sinceRepot: 728)
let chores = [Room(name: "Кухня", plants: [fed, potted])]
Season.growing = true
let chore = Reminder.chore(in: chores)!
check(chore.plant.name == "Кактус" && chore.repot,
      "ближайший уход — пересадка кактуса через два дня")
check(Reminder.text(for: chore), "«Кактус» просится в горшок побольше",
      "строка уведомления о пересадке")
Season.growing = false
potted.care?.repotEvery = nil
fed.care?.duties = [.turn: 0]
potted.care?.duties = [.turn: 0]
check(Reminder.chore(in: [Room(name: "Кухня", plants: [fed, potted])])
      .map { $0.plant.name } == "Фиалка"
      && Reminder.chore(in: [Room(name: "Кухня", plants: [fed, potted])])!.repot,
      "зимой о подкормке не напоминают — только о пересадке")
fed.care?.duties = [.turn: 14]
fed.care?.dutiesSince = [.turn: 13]
let turn = Reminder.chore(in: [Room(name: "Кухня", plants: [fed, potted])])
check(turn?.kind == .duty(.turn) && turn.map(Reminder.title(for:)) == "Пора повернуть к свету",
      "поворот к свету через день — ближе пересадки")
check(turn.map(Reminder.text(for:)) ?? "",
      "«Фиалка» клонится к окну — поверните другим боком",
      "строка уведомления о повороте")
Season.growing = true

print("склонение растений в уведомлении:")
func many(_ n: Int) -> String {
    Reminder.text(for: Reminder.Due(plant: plantNamed("Х", moisture: 0,
                                                      dryingDays: 1),
                                    others: n, after: 0))
}
check(many(1), "«Х» и ещё 1 растение просят воды", "1 растение")
check(many(2), "«Х» и ещё 2 растения просят воды", "2 растения")
check(many(5), "«Х» и ещё 5 растений просят воды", "5 растений")

print("дача:")
do {
    var beds = Room(name: "Грядки", plants: [
        plantNamed("Томат", moisture: 0.3, dryingDays: 3),
        plantNamed("Огурец", moisture: 0.9, dryingDays: 2),
        plantNamed("Пугало", moisture: 1, dryingDays: 0),
    ])
    beds.dacha = true
    var porch = Room(name: "Веранда", plants: [
        plantNamed("Герань", moisture: 0.5, dryingDays: 6),
    ])
    porch.dacha = true
    let flat = Room(name: "Кухня", plants: [
        plantNamed("Базилик", moisture: 0.5, dryingDays: 4),
    ])
    let all = [flat, beds, porch]
    check(Dacha.rooms(all).map(\.name) == ["Грядки", "Веранда"],
          "дачные комнаты — отмеченные")
    check(Dacha.home(all).map(\.name) == ["Кухня"],
          "обычным напоминаниям — остальные")
    check(Dacha.open(all).map(\.name) == ["Грядки"],
          "дождь — только без крыши: веранда под навесом")
    check(Climate.open("Огород") && Climate.open("Палисадник")
          && !Climate.open("Рассада") && !Climate.open("Балкон")
          && !Climate.open("Теплица") && !Climate.open("Дом"),
          "без крыши — огород и палисадник, но не рассада, балкон и теплица")
    check(Climate.outdoor("Огород") && Climate.outdoor("Грядки")
          && Climate.outdoor("Балкон") && !Climate.outdoor("Теплица"),
          "огород и грядки чувствуют погоду целиком, как балкон")

    let arrival = Dacha.arrival(in: all)!
    check(arrival.ids == ["Томат", "Огурец", "Герань"],
          "по приезде — все дачные, что сохнут, а пугало не поливают")
    check(Dacha.text(for: arrival), "Вы на даче — полить: 3 растения",
          "строка уведомления по приезде")
    check(Dacha.text(for: Dacha.Arrival(ids: ["Томат"])),
          "Вы на даче — полить: 1 растение", "одно растение")
    check(Dacha.arrival(in: [flat]) == nil, "без дачи уведомления нет")
    check(Dacha.arrival(in: [Room(name: "Сарай", plants: [], dacha: true)])
            == nil, "пустая дача — тоже")

    check(Dacha.gain(1.5) == 0, "морось землю не промочит")
    check(round2(Dacha.gain(7)), "0.50",
          "пять миллиметров сверх мороси — полполива")
    check(Dacha.gain(40) == 1, "ливень — как полный полив, не больше")

    var clock = Calendar(identifier: .gregorian)
    clock.timeZone = TimeZone(identifier: "Europe/Moscow")!
    let noon = clock.date(from: DateComponents(year: 2026, month: 7, day: 10,
                                               hour: 12))!
    func at(_ hours: Double) -> Date { noon.addingTimeInterval(hours * 3_600) }
    let past = [
        Dacha.Hour(start: at(-5), millimeters: 4, chance: 1),
        Dacha.Hour(start: at(-4), millimeters: 3, chance: 1),
        Dacha.Hour(start: at(-1), millimeters: 1, chance: 1),
        Dacha.Hour(start: at(0), millimeters: 9, chance: 1),
    ]
    let fell = Dacha.fallen(past, from: at(-4.5), to: at(0.5))
    check(round2(fell.millimeters), "4.00",
          "в счёт — целые часы после отсчёта; идущий — в следующий раз")
    check(fell.until == noon, "учтено до конца последнего целого часа")
    let again = Dacha.fallen(past, from: fell.until!, to: at(1.5))
    check(round2(again.millimeters), "9.00", "в следующий раз — только новое")
    check(Dacha.fallen(past, from: at(1), to: at(1.5)).until == nil,
          "нового не выпало — отсчёт стоит")

    let tomorrow = clock.date(byAdding: .day, value: 1,
                              to: clock.startOfDay(for: noon))!
    let wet = [
        Dacha.Hour(start: tomorrow.addingTimeInterval(9 * 3_600),
                   millimeters: 2, chance: 0.7),
        Dacha.Hour(start: tomorrow.addingTimeInterval(10 * 3_600),
                   millimeters: 1.5, chance: 0.4),
    ]
    check(Dacha.promised(wet, now: noon, calendar: clock) == tomorrow,
          "завтра дождь — можно не поливать")
    let unsure = wet.map { hour -> Dacha.Hour in
        var hour = hour
        hour.chance = 0.3
        return hour
    }
    check(Dacha.promised(unsure, now: noon, calendar: clock) == nil,
          "дождь маловероятен — молчим")
    check(Dacha.promised([wet[0]], now: noon, calendar: clock) == nil,
          "пара миллиметров завтра — не повод")
    check(Dacha.promised([Dacha.Hour(start: at(2), millimeters: 8,
                                      chance: 0.9)],
                         now: noon, calendar: clock) == nil,
          "дождь сегодня — не завтра")

    var rain = Dacha.Rainfall(counted: noon, checked: noon, promised: tomorrow)
    check(Dacha.tomorrow(rain, now: noon, calendar: clock),
          "подсказка — пока обещанное и правда завтра")
    check(!Dacha.tomorrow(rain, now: tomorrow.addingTimeInterval(3_600),
                          calendar: clock),
          "обещанный день наступил — подсказка уходит")
    check(!Dacha.lately(rain, now: noon), "дождя не было — и строки нет")
    rain.soaked = noon
    check(Dacha.lately(rain, now: at(20)) && !Dacha.lately(rain, now: at(25)),
          "«Прошёл дождь» — сутки")
    check(!Dacha.lately(nil) && !Dacha.tomorrow(nil),
          "погоды на даче нет — дождевая часть молчит")
    check(Dacha.rainLine(rain, now: at(20), calendar: clock) ?? "—",
          "Дождь: полив отложен до завтра", "прошёл дождь — одна плашка")
    var promisedOnly = Dacha.Rainfall(counted: noon, checked: noon,
                                      promised: tomorrow)
    check(Dacha.rainLine(promisedOnly, now: noon, calendar: clock) != nil
          && Dacha.rainLine(promisedOnly, now: noon, calendar: clock)!
              .hasPrefix("Дождь: полив отложен до ")
          && Dacha.rainLine(promisedOnly, now: noon, calendar: clock)
              != "Дождь: полив отложен до завтра",
          "обещан завтра — до послезавтра, с датой")
    promisedOnly.soaked = noon
    check(Dacha.rainLine(promisedOnly, now: noon, calendar: clock)
              == Dacha.rainLine(Dacha.Rainfall(counted: noon, checked: noon,
                                               promised: tomorrow),
                                now: noon, calendar: clock),
          "прошёл и обещан — всё равно одна плашка, по дальнему сроку")
    check(Dacha.rainLine(nil, now: noon, calendar: clock) == nil,
          "нет дождя — нет плашки")
    check(!Dacha.onlyThere(true, located: false)
          && Dacha.onlyThere(true, located: true),
          "без геопозиции «только на даче» выключается")

    let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("sprout-dacha-\(UUID().uuidString)")
    try! FileManager.default.createDirectory(at: folder,
                                             withIntermediateDirectories: true)
    Store.testing = folder
    defer {
        Store.testing = nil
        try? FileManager.default.removeItem(at: folder)
    }
    var probed = plantNamed("Перец", moisture: 0.2, dryingDays: 4)
    probed.sensor = Sensor(kind: .flora, id: "a", name: "Flower care")
    beds.plants.append(probed)
    let yard = Garden(first: Seed.state)
    yard.rooms = [flat, beds, porch]
    let log = yard.log.count
    yard.settle("Кухня", dacha: true)
    check(yard.rooms[0].atDacha, "кухня уехала на дачу")
    yard.settle("Кухня", dacha: false)
    check(yard.rooms[0].dacha == nil, "вернулась — отметки нет вовсе")
    yard.soak(Set(Dacha.open(yard.rooms).map(\.name)), by: 0.5)
    let soaked = yard.rooms[1].plants.map { round2($0.moisture) }
    check(soaked == ["0.80", "1.00", "1.00", "0.20"],
          "дождь намочил грядки до края, а у перца с датчиком влажность своя")
    check(yard.rooms[2].plants[0].moisture == 0.5
          && yard.rooms[0].plants[0].moisture == 0.5,
          "веранду и кухню дождь не тронул")
    check(yard.log.count == log, "дождь — не полив хозяина: журнал тот же")
    let file = try! JSONEncoder().encode(yard.state)
    let read = try! JSONDecoder().decode(GardenState.self, from: file)
    check(read.rooms.map(\.atDacha) == [false, true, true],
          "отметка дачи переживает запись в файл")
    let before = #"{"name":"Кухня","plants":[]}"#
    check((try? JSONDecoder().decode(Room.self, from: Data(before.utf8)))?
            .atDacha == false,
          "комната прежней сборки читается и не на даче")
}

print("общий сад:")
do {
    let stretch = (Season.stretch, Climate.stretch, Climate.boost)
    Season.stretch = 1
    Climate.stretch = 1
    Climate.boost = 1
    defer {
        (Season.stretch, Climate.stretch, Climate.boost) = stretch
    }
    var clock = Calendar(identifier: .gregorian)
    clock.timeZone = TimeZone(identifier: "Europe/Moscow")!
    let noon = clock.date(from: DateComponents(year: 2026, month: 7, day: 10,
                                               hour: 12))!
    func at(_ seconds: Double) -> Date { noon.addingTimeInterval(seconds) }
    typealias Mark = Family.Mark

    check(Family.name(.plant, "baksik"), "plant-baksik", "имя записи растения")
    check(Family.kind(of: "pour-x-1") == .pour && Family.kind(of: "x") == nil,
          "вид записи — по началу имени")
    check(Family.id(of: "photo-A1.jpg"), "A1.jpg",
          "у снимка в имени записи — имя файла")
    let odd = Family.name(.plant, "Кактус 2")
    check(odd.hasPrefix("plant-h") && Family.safe(Family.id(of: odd)),
          "кириллица в номере — отпечатком латиницей")
    check(Family.roomKey("Кухня") == Family.roomKey(" кухня "),
          "ключ комнаты — от имени, без регистра и пробелов")
    check(!Family.safe(file: "../garden.json") && !Family.safe(file: ".x")
          && Family.safe(file: "A-1.jpg"),
          "имя файла из чужой записи — только простое")

    func places(_ ranks: [Double?]) -> String {
        Family.rank(ranks).map { String(format: "%g", $0) }
            .joined(separator: " ")
    }
    check(places([1, 2, 3]), "1 2 3", "порядок не нарушен — места те же")
    check(places([nil, nil]), "1 2", "без мест — по порядку")
    check(places([3, nil, nil]), "3 4 5", "новые — в хвост")
    check(places([1, nil, 2]), "1 1.5 2", "вставленное — между соседями")
    check(places([nil, 7]), "6 7", "в голову — перед первым")
    check(places([2, 1, 3]), "2 2.5 3",
          "передвинутому — одно новое место, остальные стоят")
    check(places([5, 5]), "5 6", "два одинаковых места — второму новое")

    let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("sprout-family-\(UUID().uuidString)")
    try! FileManager.default.createDirectory(at: folder,
                                             withIntermediateDirectories: true)
    Store.testing = folder
    defer {
        Store.testing = nil
        try? FileManager.default.removeItem(at: folder)
    }
    let yard = Garden(first: Seed.state)
    yard.rooms = [Room(name: "Кухня", plants: [
        plantNamed("Баксик", moisture: 0.5, dryingDays: 6),
    ])]
    yard.rename("Баксик", to: "Бакс")
    let renamed = yard.rooms[0].plants[0]
    check(renamed.edited != nil && renamed.wet == nil && renamed.tended == nil,
          "новая кличка — правка, влажность и уход не тронуты")
    yard.water("Баксик", anyway: true)
    check(yard.rooms[0].plants[0].wet != nil, "полив — событие влажности")
    yard.feed("Баксик")
    check(yard.rooms[0].plants[0].tended != nil, "подкормка — событие ухода")
    let stamped = yard.rooms[0].plants[0]
    yard.advance(to: Date().addingTimeInterval(86_400))
    let dried = yard.rooms[0].plants[0]
    check(dried.moisture < stamped.moisture && dried.edited == stamped.edited
          && dried.wet == stamped.wet && dried.tended == stamped.tended,
          "высыхание — не правка: отметки те же")

    let me = Family.Hand(id: "me", name: "Миша", she: false)
    var rooms = [
        Room(name: "Кухня", plants: [
            plantNamed("А", moisture: 0.5, dryingDays: 6),
            plantNamed("Б", moisture: 0.5, dryingDays: 6),
        ]),
        Room(name: "Балкон", plants: []),
    ]
    var log = [Watering(plant: "А", when: noon)]
    var book = Family.Book()
    check(Family.settle(&rooms, &log, book: book, hand: me, now: noon),
          "первый разбор: ключи, места, подписи")
    check(rooms[0].key == Family.roomKey("Кухня")
          && rooms.map(\.rank) == [1, 2]
          && rooms[0].plants.map(\.rank) == [1, 2],
          "ключ — от имени, места — по порядку")
    check(log[0].id == Family.pourID(Watering(plant: "А", when: noon))
          && log[0].by == "Миша" && log[0].hand == "me" && log[0].she == false,
          "свой полив — с номером и подписью")
    check(!Family.settle(&rooms, &log, book: book, hand: me, now: noon),
          "второй разбор ничего не меняет")
    check(rooms[0].plants.allSatisfy { $0.edited == nil },
          "новое правкой не отмечено: на сервере его ещё нет")
    var plan = Family.outgoing(rooms, log, book: book, has: { _ in true })
    check(plan.saves.count == 5 && plan.deletes.isEmpty,
          "новый сад уходит целиком: комнаты, растения, полив")

    func acknowledge(_ rooms: [Room], _ log: [Watering],
                     _ book: inout Family.Book) {
        for room in rooms {
            book.known[Family.name(.room, room.key!)] =
                Family.mark(of: Family.body(room), tag: nil)
            for plant in room.plants {
                book.known[Family.name(.plant, plant.id)] = Family.mark(
                    of: Family.body(plant, in: room, at: noon), tag: nil)
            }
        }
        for entry in log where entry.id != nil {
            book.known[Family.name(.pour, entry.id!)] = Mark()
        }
        book.shown = Family.photos(rooms)
    }
    acknowledge(rooms, log, &book)
    check(Family.outgoing(rooms, log, book: book, has: { _ in true }).isEmpty,
          "всё ушло — отправлять нечего")

    rooms[0].plants.swapAt(0, 1)
    Family.settle(&rooms, &log, book: book, hand: me, now: at(60))
    plan = Family.outgoing(rooms, log, book: book, has: { _ in true })
    check(plan.saves == [Family.name(.plant, "А")]
          && rooms[0].plants[1].edited == at(60),
          "передвинули — уходит одно растение, с отметкой правки")
    rooms[0].name = "Кухонька"
    Family.settle(&rooms, &log, book: book, hand: me, now: at(61))
    check(rooms[0].edited == at(61)
          && Family.outgoing(rooms, log, book: book, has: { _ in true }).saves
              .contains(Family.name(.room, rooms[0].key!)),
          "комнату переименовали — уходит и она")
    acknowledge(rooms, log, &book)

    // Маша переименовала А, а мы тем временем его полили.
    let kitchen = rooms[0]
    var theirs = kitchen.plants.first { $0.id == "А" }!
    theirs.name = "Алоэ"
    theirs.edited = at(120)
    var arrival = Family.Arrival()
    arrival.plants = [Family.body(theirs, in: kitchen, at: at(120))]
    var mine = rooms
    var mineLog = log
    if let index = mine[0].plants.firstIndex(where: { $0.id == "А" }) {
        mine[0].plants[index].moisture = 1
        mine[0].plants[index].wet = at(150)
    }
    var outcome = Family.apply(arrival, to: &mine, log: &mineLog, book: &book,
                               me: "me", now: at(180))
    var merged = mine[0].plants.first { $0.id == "А" }!
    check(merged.name == "Алоэ", "кличка — с сервера: своей правки клички нет")
    check(merged.moisture == 1 && merged.wet == at(150),
          "свой полив остался: влажность — по своей отметке")
    check(outcome.wet.isEmpty && outcome.recast,
          "чужой влажности не пришло, а кличка сменилась — Siri и виджету")
    check(Family.outgoing(mine, mineLog, book: book, has: { _ in true }).saves
              == [Family.name(.plant, "А")],
          "свой полив уйдёт на сервер")

    // Обе правки клички: побеждает поздняя.
    if let index = mine[0].plants.firstIndex(where: { $0.id == "А" }) {
        mine[0].plants[index].name = "Агава"
        mine[0].plants[index].edited = at(200)
    }
    theirs.name = "Алоэ вера"
    theirs.edited = at(190)
    arrival.plants = [Family.body(theirs, in: kitchen, at: at(190))]
    _ = Family.apply(arrival, to: &mine, log: &mineLog, book: &book, me: "me",
                     now: at(220))
    check(mine[0].plants.first { $0.id == "А" }!.name == "Агава",
          "своя правка новее — остаётся")
    theirs.edited = at(210)
    arrival.plants = [Family.body(theirs, in: kitchen, at: at(210))]
    _ = Family.apply(arrival, to: &mine, log: &mineLog, book: &book, me: "me",
                     now: at(220))
    check(mine[0].plants.first { $0.id == "А" }!.name == "Алоэ вера",
          "чужая новее — побеждает она")
    theirs.name = "Алоэ древовидное"
    theirs.edited = at(10)
    arrival.plants = [Family.body(theirs, in: kitchen, at: at(230))]
    _ = Family.apply(arrival, to: &mine, log: &mineLog, book: &book, me: "me",
                     now: at(230))
    check(mine[0].plants.first { $0.id == "А" }!.name == "Алоэ древовидное",
          "своей правки нет — верх у сервера, даже со старой отметкой")

    // Чужой полив пришёл: влажность досохла по дороге, датчик остался свой.
    if let index = mine[0].plants.firstIndex(where: { $0.id == "Б" }) {
        mine[0].plants[index].sensor = Sensor(kind: .flora, id: "s",
                                              name: "Flower care")
    }
    var poured = mine[0].plants.first { $0.id == "Б" }!
    poured.moisture = 1
    poured.wet = at(300)
    poured.sensor = nil
    arrival.plants = [Family.body(poured, in: kitchen, at: at(300))]
    outcome = Family.apply(arrival, to: &mine, log: &mineLog, book: &book,
                           me: "me", now: at(300 + 86_400))
    merged = mine[0].plants.first { $0.id == "Б" }!
    check(round2(merged.moisture), "0.83",
          "чужой полив за сутки в пути досох: сутки из шести")
    check(merged.sensor?.id == "s" && outcome.wet == ["Б"],
          "датчик — свой, влажность — пришедшая")

    // Растение из комнаты, которой ещё нет, и сама комната следом.
    var newcomer = plantNamed("В", moisture: 1, dryingDays: 3)
    newcomer.rank = 1
    arrival = Family.Arrival()
    arrival.plants = [Family.PlantBody(plant: newcomer, room: "nbeds",
                                       roomName: "Грядки", at: at(400))]
    outcome = Family.apply(arrival, to: &mine, log: &mineLog, book: &book,
                           me: "me", now: at(400))
    check(mine.last?.name == "Грядки" && mine.last?.key == "nbeds"
          && mine.last?.plants.map(\.id) == ["В"] && outcome.recast,
          "растение пришло раньше комнаты — комната заводится по имени")
    arrival = Family.Arrival()
    arrival.rooms = [Family.RoomBody(key: "nbeds", name: "Огород",
                                     dacha: true, rank: 3, edited: at(390))]
    _ = Family.apply(arrival, to: &mine, log: &mineLog, book: &book, me: "me",
                     now: at(410))
    check(mine.last?.name == "Огород" && mine.last?.atDacha == true,
          "пришла комната — имя и дача с сервера")

    // Поливы сливаются по номеру; подпись — у чужих.
    let masha = Watering(plant: "А", when: at(900), left: 0.4, id: "m1",
                         by: "Маша", hand: "masha", she: true)
    arrival = Family.Arrival()
    arrival.pours = [masha, masha]
    let count = mineLog.count
    outcome = Family.apply(arrival, to: &mine, log: &mineLog, book: &book,
                           me: "me", now: at(420))
    check(mineLog.count == count + 1 && outcome.news == [masha],
          "чужой полив ложится в журнал один раз и просится в уведомление")
    outcome = Family.apply(arrival, to: &mine, log: &mineLog, book: &book,
                           me: "me", now: at(430))
    check(mineLog.count == count + 1 && outcome.news.isEmpty,
          "пришёл снова — уже есть")
    var echo = Family.Arrival()
    echo.pours = [mineLog.first { $0.hand == "me" }!]
    check(Family.apply(echo, to: &mine, log: &mineLog, book: &book, me: "me",
                       now: at(440)).news.isEmpty,
          "свой полив вернулся с сервера — не новость")
    var twin = [Watering(plant: "А", when: noon)]
    var mirror = Family.Arrival()
    mirror.pours = [Watering(plant: "А", when: noon,
                             id: Family.pourID(Watering(plant: "А", when: noon)),
                             by: "Миша", hand: "me", she: false)]
    var spare = Family.Book()
    var none: [Room] = []
    _ = Family.apply(mirror, to: &none, log: &twin, book: &spare, me: "me",
                     now: at(450))
    check(twin.count == 1 && twin[0].id != nil,
          "та же запись из резервной копии не задваивается")

    check(Family.credit(masha, me: "me", now: at(1_200), calendar: clock) ?? "—",
          "Полила Маша, 12:15", "подпись чужого полива сегодня")
    check(Family.credit(Watering(plant: "А", when: at(-86_400), id: "x",
                                 by: "Миша", hand: "misha", she: false),
                        me: "me", now: at(600), calendar: clock) ?? "—",
          "Полил Миша, вчера", "вчерашний — без времени")
    check(Family.credit(Watering(plant: "А", when: at(-5 * 86_400), id: "x",
                                 by: "Маша", hand: "masha", she: true),
                        me: "me", now: at(600), calendar: clock) ?? "—",
          "Полила Маша, 5 июля", "раньше — с датой")
    check(Family.credit(mineLog.first { $0.hand == "me" }!, me: "me",
                        now: at(600), calendar: clock) == nil
          && Family.credit(Watering(plant: "А", when: noon), me: "me",
                           now: at(600), calendar: clock) == nil,
          "свой полив и полив без подписи — без подписи")
    check(Family.news(name: "Маша", she: true, plants: ["Баксик"]),
          "Маша полила: Баксик", "уведомление: одно растение")
    check(Family.news(name: "Миша", she: false, plants: ["Баксик", "Шуба"]),
          "Миша полил: Баксик и Шуба", "уведомление: два")
    check(Family.news(name: "Маша", she: true,
                      plants: ["А", "Б", "В", "Г", "Д"]),
          "Маша полила: А, Б и ещё 3 растения", "уведомление: много")
    check(Family.she("Маша") && Family.she("Анна Петрова") && Family.she("Юля")
          && !Family.she("Миша") && !Family.she("Никита")
          && !Family.she("Илья") && !Family.she("Игорь") && !Family.she(""),
          "полил или полила — догадка по имени")

    // Двое полили одно растение за пять минут, не зная друг о друге: в
    // журнале одна запись, ранняя, — на обоих телефонах одна и та же.
    let early = Watering(plant: "Б", when: at(4_700), id: "early", by: "Маша",
                         hand: "masha", she: true)
    let late = Watering(plant: "Б", when: at(5_000), id: "late", by: "Миша",
                        hand: "me", she: false)
    var mishaLog = [late]
    var mishaBook = Family.Book()
    var mishaRooms: [Room] = []
    var fromMasha = Family.Arrival()
    fromMasha.pours = [early]
    outcome = Family.apply(fromMasha, to: &mishaRooms, log: &mishaLog,
                           book: &mishaBook, me: "me", now: at(5_100))
    check(mishaLog == [early] && outcome.news.isEmpty,
          "близнец раньше своего — остаётся он, без уведомления")
    var mashaLog = [early]
    var mashaBook = Family.Book()
    var fromMisha = Family.Arrival()
    fromMisha.pours = [late]
    _ = Family.apply(fromMisha, to: &mishaRooms, log: &mashaLog,
                     book: &mashaBook, me: "masha", now: at(5_100))
    check(mashaLog == [early], "поздний близнец в журнал не ложится")
    check(Family.outgoing([], mashaLog, book: mashaBook, has: { _ in true })
              .deletes == [Family.name(.pour, "late")],
          "и уходит с сервера: сад сходится к одной записи")
    var apart = [late]
    var apartBook = Family.Book()
    var far = Family.Arrival()
    far.pours = [Watering(plant: "Б", when: at(5_000 + 11 * 60), id: "far",
                          by: "Маша", hand: "masha", she: true)]
    _ = Family.apply(far, to: &mishaRooms, log: &apart, book: &apartBook,
                     me: "me", now: at(6_000))
    check(apart.count == 2, "через одиннадцать минут — уже второй полив")

    // «Полила Маша, 5 мин назад» и вопрос перед вторым поливом.
    check(Family.recent("Б", in: [early], me: "me", now: at(5_000)) == early,
          "чужой полив пять минут назад — на карточке")
    check(Family.recent("Б", in: [early], me: "masha", now: at(5_000)) == nil
          && Family.recent("Б", in: [early], me: "me",
                           now: at(4_700 + 3_700)) == nil
          && Family.recent("Б", in: [Watering(plant: "Б", when: at(4_700))],
                           me: "me", now: at(5_000)) == nil,
          "свой, старше часа и без подписи — не показываем")
    check(Family.ago(early, now: at(5_000)) ?? "—", "Полила Маша, 5 мин назад",
          "подпись на карточке")
    check(Family.ago(late, now: at(5_020)) ?? "—", "Полил Миша, только что",
          "меньше минуты — «только что»")
    check(Family.again(early, now: at(5_000)),
          "Маша уже полила 5 мин назад. Всё равно полить?",
          "вопрос перед вторым поливом")

    // «Ожидает отправки» — пока сервер не знает запись.
    var sentBook = Family.Book()
    check(Family.waiting(Watering(plant: "Б", when: at(1)), book: sentBook)
          && Family.waiting(early, book: sentBook),
          "без номера и неизвестная серверу — ожидает отправки")
    sentBook.known[Family.name(.pour, "early")] = Family.Mark()
    check(!Family.waiting(early, book: sentBook), "сервер знает — ушла")

    // Стереть сад может только хозяин.
    check(!Family.mayErase(.guest) && Family.mayErase(.own)
          && Family.mayErase(.off), "стереть сад — не гостю")

    // Удаления.
    if let index = mine[0].plants.firstIndex(where: { $0.id == "А" }) {
        mine[0].plants[index].shot = "A.jpg"
    }
    arrival = Family.Arrival()
    arrival.gone = [Family.name(.plant, "А")]
    outcome = Family.apply(arrival, to: &mine, log: &mineLog, book: &book,
                           me: "me", now: at(700))
    check(!mine.flatMap(\.plants).contains { $0.id == "А" }
          && outcome.dropped.isEmpty && outcome.recast,
          "растение удалили на другом телефоне — уходит и отсюда")
    check(mineLog.contains { $0.plant == "А" }, "журнал его поливов остаётся")
    arrival.gone = [Family.name(.photo, "A.jpg"), Family.name(.photo, "B.jpg")]
    if let index = mine[0].plants.firstIndex(where: { $0.id == "Б" }) {
        mine[0].plants[index].portrait = "B.jpg"
    }
    outcome = Family.apply(arrival, to: &mine, log: &mineLog, book: &book,
                           me: "me", now: at(705))
    check(outcome.dropped == ["A.jpg"],
          "снимок уходит с диска с его записью — если на него не ссылаются")
    let beds = Family.name(.room, "nbeds")
    arrival.gone = [beds]
    _ = Family.apply(arrival, to: &mine, log: &mineLog, book: &book, me: "me",
                     now: at(710))
    check(mine.contains { $0.key == "nbeds" } && book.gone.contains(beds)
          && !Family.outgoing(mine, mineLog, book: book, has: { _ in true })
              .saves.contains(beds),
          "удалённая комната с растениями остаётся, но не отправляется заново")
    arrival.gone = [Family.name(.plant, "В")]
    _ = Family.apply(arrival, to: &mine, log: &mineLog, book: &book, me: "me",
                     now: at(720))
    check(!mine.contains { $0.key == "nbeds" } && book.gone.isEmpty,
          "опустела — уходит и она")
    arrival.gone = [Family.name(.pour, "m1")]
    _ = Family.apply(arrival, to: &mine, log: &mineLog, book: &book, me: "me",
                     now: at(730))
    check(!mineLog.contains { $0.id == "m1" }, "удалённый полив уходит")

    // Снимки: с сервера уходит только тот, на который здесь перестали
    // ссылаться; чужой, пришедший раньше растения, ждёт.
    var shots = Family.Book()
    shots.known[Family.name(.photo, "early.jpg")] = Mark()
    shots.known[Family.name(.photo, "old.jpg")] = Mark()
    shots.shown = ["old.jpg"]
    var pot = plantNamed("Г", moisture: 1, dryingDays: 5)
    pot.shot = "new.jpg"
    pot.rank = 1
    let shelf = [Room(name: "Полка", plants: [pot], key: "nshelf", rank: 1)]
    plan = Family.outgoing(shelf, [], book: shots,
                           has: { $0 == "new.jpg" })
    check(plan.deletes == [Family.name(.photo, "old.jpg")]
          && plan.saves.contains(Family.name(.photo, "new.jpg")),
          "снимки: новый уходит, брошенный удаляется, чужой ждёт")
    check(!Family.outgoing(shelf, [], book: shots, has: { _ in false }).saves
              .contains(Family.name(.photo, "new.jpg")),
          "файла нет на телефоне — и отправлять нечего")

    // Новый телефон: нетронутый макет не попадает в общий сад.
    check(Family.pristine(Seed.rooms, []), "новый сад — макетный")
    check(!Family.pristine(Seed.rooms, [Watering(plant: "pr", when: noon)]),
          "политый — уже не макет")
    var fresh = Seed.rooms
    var cloud = Family.Book()
    cloud.known[Family.name(.plant, "baksik")] = Mark()
    check(Family.prune(&fresh, log: [], book: cloud)
          && fresh.flatMap(\.plants).map(\.id) == ["baksik"]
          && fresh.count == 1,
          "из макета остаётся то, что есть в iCloud; пустые комнаты — долой")
    var used = Seed.rooms
    Family.prune(&used, log: [Watering(plant: "pr", when: noon)],
                 book: Family.Book())
    check(used.flatMap(\.plants).map(\.id) == ["pr"],
          "политое макетное растение — уже своё, остаётся")

    var twins = [Room(name: "Кухня", plants: [], key: "a"),
                 Room(name: "кухня", plants: [], key: "b")]
    Family.dedupe(&twins)
    check(twins.map(\.name) == ["Кухня", "кухня 2"],
          "две комнаты с одним именем — вторая с номером")

    let empty = try? JSONDecoder().decode(Family.Ledger.self,
                                          from: Data("{}".utf8))
    check(empty?.mode == .off && empty?.own.primed == false,
          "пустая книга синхронизации читается")
    var ledger = Family.Ledger()
    ledger.mode = .guest
    ledger.book = book
    let again = try? JSONDecoder().decode(
        Family.Ledger.self, from: JSONEncoder().encode(ledger))
    check(again == ledger && again?.guest == book && again?.own.known.isEmpty
              == true,
          "книга переживает запись, и книга гостя — своя")
    let old = #"{"plant":"x","when":0}"#
    let pour = try? JSONDecoder().decode(Watering.self, from: Data(old.utf8))
    check(pour != nil && pour?.id == nil && pour?.by == nil,
          "полив прежней сборки читается — без номера и подписи")
    let state = GardenState(owner: "", rooms: rooms, savedAt: noon, log: log)
    let read = try! JSONDecoder().decode(GardenState.self,
                                         from: JSONEncoder().encode(state))
    check(read.rooms.map(\.key) == rooms.map(\.key)
          && read.rooms[0].plants.map(\.rank) == rooms[0].plants.map(\.rank)
          && read.log == log,
          "ключи, места и подписи переживают запись в файл")

    // Один владелец, два устройства. Через границу передаются именно
    // сериализованные тела записей, у каждого устройства своя книга.
    do {
        func throughCloud<T: Codable>(_ body: T) -> T {
            try! JSONDecoder().decode(T.self, from: JSONEncoder().encode(body))
        }
        var fern = plantNamed("fern", moisture: 0.6, dryingDays: 7)
        fern.shot = "fern.jpg"
        fern.note = "В тени"
        fern.sensor = Sensor(kind: .flora, id: "phone", name: "Flower care")
        fern.scan = "fern.usdz"
        var phone = [Room(name: "Студия", plants: [fern])]
        var pours = [Watering(plant: fern.id, when: at(-3_600)),
                     Watering(plant: fern.id, when: noon)]
        var phoneBook = Family.Book()
        Family.settle(&phone, &pours, book: phoneBook, hand: me, now: noon)
        acknowledge(phone, pours, &phoneBook)
        phoneBook.known["photo-fern.jpg"] = Mark()

        var mac = Seed.blank.rooms
        var journal = Seed.blank.log
        var macBook = Family.Book()
        var first = Family.Arrival()
        first.rooms = [throughCloud(Family.body(phone[0]))]
        first.plants = [throughCloud(Family.body(phone[0].plants[0],
                                                 in: phone[0], at: noon))]
        first.photos = ["fern.jpg"]
        first.pours = throughCloud(pours)
        let received = Family.apply(first, to: &mac, log: &journal,
                                    book: &macBook, me: me.id, now: noon)
        macBook.shown = Family.photos(mac)
        check(received.news.isEmpty && journal == pours && mac.count == 1
              && mac[0].plants.first?.note == fern.note
              && mac[0].plants.first?.shot == fern.shot
              && mac[0].plants.first?.sensor == nil
              && mac[0].plants.first?.scan == nil,
              "iPhone → Mac: тот же сад без уведомлений о своих поливах, датчика и скана")
        check(Family.outgoing(mac, journal, book: macBook, has: { _ in true }).isEmpty,
              "чистый Mac не отправляет принятую копию обратно")

        // На Mac поправили дату, на iPhone одновременно отметили почву.
        let original = pours[1]
        let key = Family.name(.pour, original.id!)
        yard.adopt(rooms: mac, log: journal, recast: true)
        check(yard.retime(original, to: at(-7_200), now: at(1))
              && yard.log.first?.id == original.id,
              "перенос на Mac сохраняет номер полива")
        mac = yard.whole
        journal = yard.log
        yard.adopt(rooms: phone, log: pours, recast: true)
        yard.note(soil: .dry, for: original)
        pours = yard.log
        check(Family.outgoing(mac, journal, book: macBook, has: { _ in true }).saves
                  == ["plant-fern", key]
              && Family.outgoing(phone, pours, book: phoneBook, has: { _ in true }).saves == [key],
              "прежний номер полива, а с переносом уходит и новая влажность")
        var update = Family.Arrival()
        update.pours = [throughCloud(pours[1])]
        update.tags[key] = Data([1])
        _ = Family.apply(update, to: &mac, log: &journal, book: &macBook,
                         me: me.id, now: at(2))
        check(journal[0].soil == .dry && journal[0].when == at(-7_200)
              && macBook.known[key]?.tag == Data([1])
              && Family.waiting(journal[0], book: macBook),
              "конфликт не теряет ни перенос, ни почву, ни версию записи сервера")
        update.pours = [throughCloud(journal[0])]
        update.plants = [throughCloud(Family.body(mac[0].plants[0], in: mac[0], at: at(3)))]
        _ = Family.apply(update, to: &phone, log: &pours, book: &phoneBook,
                         me: me.id, now: at(3))
        _ = Family.apply(update, to: &mac, log: &journal, book: &macBook,
                         me: me.id, now: at(3))
        check(journal == pours && pours.map(\.when) == [at(-7_200), at(-3_600)]
              && phone[0].plants[0].moisture == mac[0].plants[0].moisture
              && phone[0].plants[0].scan == fern.scan
              && !Family.waiting(journal[0], book: macBook)
              && !Family.waiting(pours[0], book: phoneBook),
              "iPhone и Mac сошлись без повторных отправок, журнал по времени")
        var collision = Family.Arrival()
        var moved = journal[0]
        moved.when = at(-3_500)
        moved.moved = at(5)
        collision.pours = [moved]
        _ = Family.apply(collision, to: &phone, log: &pours, book: &phoneBook,
                         me: me.id, now: at(5))
        check(pours.map(\.when) == [at(-3_600)]
              && Family.outgoing(phone, pours, book: phoneBook, has: { _ in true }).deletes == [key],
              "перенос в окно другого полива не создаёт дубликат")
        var deletion = Family.Arrival()
        deletion.gone = [key, "plant-fern", "photo-fern.jpg"]
        let removed = Family.apply(deletion, to: &mac, log: &journal,
                                   book: &macBook, me: me.id, now: at(4))
        check(removed.dropped == ["fern.jpg"] && journal.count == 1
              && mac[0].plants.isEmpty
              && Family.outgoing(mac, journal, book: macBook, has: { _ in true }).isEmpty,
              "после удаления с iPhone Mac не возвращает полив, растение и снимок")
    }
}

print("код соперника:")
let mine = Rival(name: "Святослав", total: 142, streak: 5, best: 9,
                 plants: 27, day: 20_350)
check(mine.code.hasPrefix(Rival.mark), "код начинается меткой с версией")
check(!mine.code.contains("+") && !mine.code.contains("/")
      && !mine.code.contains("="),
      "в коде нет знаков, которые портит переписка")
let back = Rival.read(mine.code)
check(back?.name ?? "—", "Святослав", "кличка вернулась целой")
check("\(back?.total ?? -1)", "142", "и счёт тоже")
check("\(back?.streak ?? -1)", "5", "и череда")
check("\(back?.best ?? -1)", "9", "и лучшая череда")
check("\(back?.plants ?? -1)", "27", "и число растений")
check("\(back?.day ?? -1)", "20350", "и день, которым помечен счёт")

check(Rival.read(mine.card)?.name ?? "—", "Святослав",
      "код находится внутри всего сообщения")
check(Rival.read("Привет! \(mine.code). До связи")?.total ?? -1 == 142,
      "точка после кода в код не входит")
check(Rival.read("совсем не то") == nil, "в тексте без кода кода и нет")
check(Rival.read("\(Rival.mark)не-код") == nil, "битый код не разбирается")
check(mine.card.contains("142 полива"),
      "в человеческой части счёт склонён по числу")

print("таблица соперников:")
let box = UserDefaults(suiteName: "check.rivals")!
box.removePersistentDomain(forName: "check.rivals")
let table = Friends(store: box)
check("\(table.rivals.count)", "0", "пустая таблица на чистом месте")
table.add(Rival(name: "Аня", total: 30, streak: 1, best: 1, plants: 2,
                day: 20_350, aim: 40))
table.add(Rival(name: "Боря", total: 10, streak: 2, best: 4, plants: 5,
                day: 20_350, aim: 70))
check(table.rivals.map(\.name).joined(separator: ", "), "Боря, Аня",
      "порядок — по «Вовремя, %», а не по числу поливов")
table.add(Rival(name: "аня", total: 99, streak: 3, best: 3, plants: 2,
                day: 20_351, aim: 90))
check("\(table.rivals.count)", "2", "тот же друг не заводит второй строки")
check(table.rivals.first?.name ?? "—", "аня", "новый счёт встал выше")
check(Friends(store: box).rivals.count == 2, "таблица пережила перезапуск")
check(table.take(mine.card, mine: "святослав") == nil,
      "свой собственный код в соперники не берётся")
check(table.take("тут кода нет", mine: "Аня") == nil,
      "и текст без кода тоже")
check(table.take(mine.card, mine: "Аня")?.name ?? "—", "Святослав",
      "а чужой — берётся")
table.remove("аня")
check(table.rivals.map(\.name).joined(separator: ", "), "Боря, Святослав",
      "убранный соперник уходит из таблицы; без доли вовремя — в конце")
box.removePersistentDomain(forName: "check.rivals")

print("друзья: сравнение садов, черенок и челлендж:")
do {
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC")!
    func at(_ day: Int, _ hour: Int) -> Date {
        utc.date(from: DateComponents(year: 2026, month: 3, day: day,
                                      hour: hour))!
    }
    // Сад целиком едет в коде соперника.
    let whole = Rival(name: "Лера", total: 120, streak: 4, best: 9, plants: 12,
                      day: 20_500, level: 5, medals: 14, kinds: 7, aim: 64,
                      weeks: 3, race: Race.Score(id: "abcdef", count: 6))
    let got = Rival.read(whole.code)
    check(got?.level == 5 && got?.medals == 14 && got?.kinds == 7
          && got?.aim == 64 && got?.weeks == 3 && got?.race?.count == 6,
          "уровень, медали, виды, меткость, недели и челлендж — в коде")
    check(Rival.read(mine.code)?.level == nil && Rival.read(mine.code) != nil,
          "код прежней сборки читается — без уровня")
    check(whole.card.contains("Уровень 5 — Хранитель подоконника."),
          "в сообщении — уровень и титул")
    check(Rival.aim([Watering(plant: "a", when: Date(), left: 0.3),
                     Watering(plant: "a", when: Date(), left: 0.5),
                     Watering(plant: "a", when: Date(), left: 0.25),
                     Watering(plant: "a", when: Date())]) == 67
          && Rival.aim([]) == nil,
          "меткость — доля поливов вовремя среди известных")

    // Черенок.
    var baksik = Plant.new(name: "Баксик", species: "Монстера", dryingDays: 9,
                           id: "b")
    var care = baksik.tending
    care.feedEvery = 21
    care.set(.mist, every: 5)
    care.set(.turn, every: nil)
    baksik.care = care
    let cutting = Cutting(plant: baksik, from: "Лера")
    let planted = Cutting.read(cutting.card)
    check(planted?.name == "Баксик" && planted?.species == "Монстера"
          && planted?.days == 9 && planted?.feed == 21 && planted?.from == "Лера",
          "черенок: кличка, вид, срок, подкормка и от кого")
    check(planted?.chores[.mist] == 5 && planted?.chores[.turn] == 0,
          "мелкий уход едет с черенком: опрыскивать раз в пять, не вертеть")
    check(cutting.card.contains("Лера делится растением: «Баксик», Монстера.")
          && cutting.card.contains("раз в 9 дней"),
          "в сообщении — что это и как поливать")
    check(Cutting.read(whole.card) == nil && Rival.read(cutting.card) == nil
          && Race.read(cutting.card) == nil,
          "коды не путаются между собой")
    check(Cutting.read(Codeword.encode(Cutting(name: "Х", species: "", days: 0,
                                               from: "Я"),
                                       mark: Cutting.mark)) == nil,
          "черенок без срока не сажается")

    // Челлендж.
    let race = Race.new(.onTime, host: "Лера", on: at(4, 15), id: "Zq-81xYwUv")
    check(race.id == "zqxywu" && race.start == Rival.day(of: at(4, 15)) + 1
          && race.days == 7,
          "челлендж — с завтрашнего дня на неделю, код шесть букв")
    let span = race.span(calendar: utc)
    check(span.start == at(5, 0) && span.end == at(12, 0),
          "неделя — с пятого по одиннадцатое марта")
    let log = [
        Watering(plant: "a", when: at(4, 20), left: 0.3),
        Watering(plant: "a", when: at(5, 9), left: 0.3),
        Watering(plant: "b", when: at(8, 9), left: 0.5),
        Watering(plant: "c", when: at(11, 22), left: 0.25),
        Watering(plant: "a", when: at(12, 9), left: 0.3),
    ]
    check(race.count(log, calendar: utc) == 2,
          "вовремя в челлендже — два полива: до и после недели не в счёт")
    let back = Race.read(race.card(calendar: utc))
    check(back == race, "челлендж возвращается из сообщения целым")
    check(race.card(calendar: utc).contains("Лера зовёт в соревнование Sprout: «Кто больше польёт вовремя»"),
          "в сообщении — кто зовёт и во что")
    var odd = race
    odd.quest = .noFlood
    check(Race.read(odd.code) == nil, "в челлендж годится не всякое задание")

    let suite = "sprout-races-check"
    let box = UserDefaults(suiteName: suite)!
    box.removePersistentDomain(forName: suite)
    defer { box.removePersistentDomain(forName: suite) }
    let friends = Friends(store: box)
    check(friends.current(at: at(6, 12), calendar: utc) == nil, "челленджа нет")
    friends.join(race)
    friends.join(race)
    check(friends.races.count == 1
          && friends.current(at: at(6, 12), calendar: utc) == race,
          "тот же челлендж — один; идёт — показывается")
    check(friends.current(at: at(15, 12), calendar: utc) == race
          && friends.current(at: at(20, 12), calendar: utc) == nil,
          "закончился — неделю висит с итогом, потом уходит")
    check(Friends(store: box).races == [race], "челлендж переживает перезапуск")
    friends.add(Rival(name: "Боря", total: 1, streak: 1, best: 1, plants: 1,
                      day: 20_500, race: Race.Score(id: race.id, count: 5)))
    friends.add(Rival(name: "Аня", total: 1, streak: 1, best: 1, plants: 1,
                      day: 20_500, race: Race.Score(id: "другой", count: 9)))
    let me = Rival(name: "Лера", total: 1, streak: 1, best: 1, plants: 1,
                   day: 20_500, race: race.score(log, calendar: utc))
    let places = friends.standings(race, mine: me)
    check(places.map(\.name) == ["Боря", "Лера"] && places.first?.count == 5,
          "места: чужие — из их кодов, кто в другом челлендже — не в таблице")
    friends.leave(race.id)
    check(friends.races.isEmpty, "из челленджа можно выйти")
    check(friends.current(at: at(6, 12), calendar: utc) == nil,
          "после выхода показывать нечего — только кнопки")
    check(friends.rivals.first { $0.name == "Боря" }?.race == nil
          && friends.rivals.first { $0.name == "Аня" }?.race?.count == 9,
          "счёт друга в этом челлендже стёрт, чужой — остаётся")
    check(Friends(store: box).rivals.first { $0.name == "Боря" }?.race == nil,
          "стёртый счёт не возвращается после перезапуска")
}

print("что разглядел телефон:")
func guessed(_ seen: [(String, Double)]) -> String {
    Species.read(seen.map { Sighting(name: $0.0, confidence: $0.1) })?
        .species ?? "—"
}
check(guessed([("plant", 0.91), ("houseplant", 0.44), ("cactus", 0.21)]),
      "Кактус", "частное слово важнее уверенного общего")
check(guessed([("plant", 0.91), ("houseplant", 0.44)]),
      "Комнатное растение", "без частного берётся общее")
check(guessed([("flowering_plant", 0.5)]), "Цветок",
      "слово ищется внутри ярлыка, а не целиком")
check(guessed([("rosemary", 0.5)]), "Розмарин",
      "розмарин не путается с розой")
check(guessed([("tree_fern", 0.5)]), "Папоротник",
      "древовидный папоротник — папоротник")
check(guessed([("cactus", 0.01), ("plant", 0.9)]), "Комнатное растение",
      "слишком слабый ярлык в расчёт не идёт")
check(guessed([("dog", 0.9), ("sofa", 0.4)]), "—",
      "на снимке без растения вида нет")
check(guessed([]), "—", "и на пустом ответе тоже")
let prickly = Species.read([Sighting(name: "cactus", confidence: 0.3)])
check("\(prickly?.dryingDays ?? 0)", "30.0",
      "кактусу подставляется месяц, а не неделя")

print("сроки полива:")
check(Species.table.allSatisfy { $0.days <= Double(Species.longest) },
      "срок любого вида помещается на барабан")
check(Species.periodLabel(1), "Раз в 1 день", "1 день")
check(Species.periodLabel(3), "Раз в 3 дня", "3 дня")
check(Species.periodLabel(7), "Раз в 7 дней", "7 дней")
check(Species.periodLabel(21), "Раз в 21 день", "21 день")

// Слово, внутри которого есть другое слово словаря, должно стоять выше него:
// «rose» выше «rosemary» — и розмарин навсегда роза.
print("порядок словаря видов:")
var shadowed: [String] = []
for (i, entry) in Species.table.enumerated() {
    for later in Species.table[(i + 1)...]
    where later.word.contains(entry.word) {
        shadowed.append("«\(later.word)» не достижимо из-за «\(entry.word)»")
    }
}
check(shadowed.isEmpty,
      "до каждого слова доходит очередь: \(shadowed)")

print("каталог видов:")
do {
    let all = Herbarium.all
    let titles = all.map(\.title)
    check(all.count == Preset.allCases.count + 5,
          "все готовые модели и пять видов классификатора: \(all.count)")
    check(Set(titles).count == titles.count, "виды не повторяются")
    check(titles == titles.sorted { Herbarium.fold($0) < Herbarium.fold($1) },
          "по алфавиту")
    check(titles.contains("Филодендрон") && titles.contains("Бамбук")
          && !titles.contains("Цветок") && !titles.contains("Деревце")
          && !titles.contains("Бонсай"),
          "виды классификатора — без общих слов и без вида без модели")
    check(all.first { $0.title == "Филодендрон" }?.preset == .monstera,
          "филодендрон — на модели монстеры")
    check(Herbarium.fold("  Ёжик "), "ежик", "«ё» как «е», без регистра и краёв")
    func found(_ query: String) -> [String] {
        Herbarium.search(query).map(\.title)
    }
    check(found("").count == all.count, "пустой запрос — весь каталог")
    check(found("монстера").first ?? "", "Монстера", "точное название — первым")
    check(found("Роз").first ?? "", "Роза",
          "начало названия — выше куска внутри")
    check(found("травы").contains("Пряные травы"), "начало слова в названии")
    check(found("щучий хвост").joined(separator: " "), "Сансевиерия",
          "по основе — к готовой модели")
    check(found("филодендрон").joined(separator: " "), "Филодендрон Монстера",
          "сам вид, потом его модель")
    check(found("цветы").isEmpty, "общее слово — не вид")
    check(found("ёлка").isEmpty && found("zz").isEmpty, "незнакомое — пусто")
    let ficus = all.first { $0.title == "Фикус" }!
    check(ficus.watering == 7 && ficus.care.feedEvery == 21
          && ficus.care.repotEvery == 365 && ficus.toxicity == .toxic,
          "фикус: полив, подкормка, пересадка, питомцы — из данных")
    check(ficus.duties.map(\.duty) == [.mist, .turn, .wipe],
          "фикус: мелкий уход вида")
    let zz = all.first { $0.preset == .zamioculcas }!
    check(zz.watering == nil, "срока полива нет в данных — его нет и в каталоге")
    check(all.first { $0.title == "Лилия" }?.toxicity == .lily,
          "лилия — смертельно для кошек")
}

print("фигурки плывут в вязкой среде:")

check(Sway.layer(column: 3, row: 5, slot: 1, era: 2)
        == Sway.layer(column: 3, row: 5, slot: 1, era: 2),
      "внутри захода слой у фигурки один и тот же")

var swayByLayer = [Int](repeating: 0, count: Sway.eases.count)
var swayMoved = 0, swayCells = 0
for column in 0..<40 {
    for row in 0..<40 {
        for slot in 0..<2 {
            let here = Sway.layer(column: column, row: row, slot: slot, era: 0)
            swayByLayer[here] += 1
            if Sway.layer(column: column, row: row, slot: slot, era: 1) != here {
                swayMoved += 1
            }
            swayCells += 1
        }
    }
}
check(swayByLayer.allSatisfy { $0 > 0 }, "все слои кому-то достались: \(swayByLayer)")
let swayEvenly = swayByLayer.allSatisfy {
    abs(Double($0) / Double(swayCells) - 0.2) < 0.03
}
check(swayEvenly, "и достались поровну: \(swayByLayer.map { round2(Double($0) * 100 / Double(swayCells)) })")
check(Double(swayMoved) / Double(swayCells) > 0.6,
      "со сменой захода плывут другие: сменили слой "
      + "\(round2(Double(swayMoved) * 100 / Double(swayCells)))%")

// Качок: цель разгоняется полсекунды, дальше телефон держат ровно.
var swayCommon = CGSize.zero
var swayPlaces = Sway.rest(at: .zero)
var swayPeak = [Double](repeating: 0, count: Sway.eases.count)
var swayPeakFrame = [Int](repeating: 0, count: Sway.eases.count)
var swayAfter = 0.0
var swayLate = 0.0
let swayRamp = 30, swayHold = 90
for swayFrame in 0..<(swayRamp + swayHold) {
    let swayGoal = CGFloat(min(Double(swayFrame) / Double(swayRamp), 1) * 14)
    let swayTarget = CGSize(width: swayGoal, height: swayGoal)
    swayCommon = CGSize(width: swayCommon.width + (swayTarget.width - swayCommon.width) * 0.12,
                    height: swayCommon.height + (swayTarget.height - swayCommon.height) * 0.12)
    swayPlaces = Sway.settle(swayPlaces, toward: swayTarget)
    let swayStep = Sway.lag(swayPlaces, behind: swayCommon)
    for (i, value) in swayStep.enumerated() {
        let size = abs(Double(value.width))
        if size > swayPeak[i] { swayPeak[i] = size; swayPeakFrame[i] = swayFrame }
    }
    if swayFrame == swayRamp + 45 {
        swayAfter = swayStep.map { abs(Double($0.width)) }.max() ?? 0
    }
    if swayFrame == swayRamp + 90 {
        swayLate = swayStep.map { abs(Double($0.width)) }.max() ?? 0
    }
}
check(swayPeak[2] < 0.001,
      "слой вровень с узором никуда не уезжает: \(round2(swayPeak[2])) pt")
check(swayPeak[0] > 1.0 && swayPeak[4] > 2.5,
      "лёгкий уходит вперёд, тяжёлый отстаёт: "
      + "\(round2(swayPeak[0])) и \(round2(swayPeak[4])) pt")
check(swayPeak.allSatisfy { $0 <= Double(Sway.limit) + 0.001 },
      "и никто не выходит за упор в \(Int(Sway.limit)) pt")
check(swayPeakFrame[4] >= swayRamp - 6,
      "тяжёлый расходится сильнее всего на исходе наклона, а не в начале: "
      + "кадр \(swayPeakFrame[4]) из \(swayRamp)")
// Доплывание: у тяжёлого слоя постоянная ~22 кадра — через ¾ секунды ещё
// около пункта, через полторы почти ноль.
check(swayAfter > 0.3 && swayAfter < 1.5,
      "через три четверти секунды после наклона фигурки ещё плывут: "
      + "\(round2(swayAfter)) pt")
check(swayLate < 0.3,
      "а через полторы — уже сошлись: \(round2(swayLate)) pt")

let swayStill = Sway.lag(Sway.rest(at: CGSize(width: 9, height: -4)),
                     behind: CGSize(width: 9, height: -4))
check(swayStill.allSatisfy { $0.width == 0 && $0.height == 0 },
      "стоячий узор — ровная сетка")

print("убрать и вернуть:")
do {
    let yard = Garden(first: Seed.state)
    yard.rooms = Seed.rooms
    let roster = yard.roster
    let bedroom = yard.rooms[0].plants.map(\.id)
    let gone = yard.remove("tapok")!
    check(gone.room == "Спальня" && gone.index == 2 && gone.roomIndex == 0,
          "запомнилось, откуда взяли")
    check(yard.plant(id: "tapok") == nil, "убранного в саду нет")
    check(yard.roster > roster, "состав сада сменился — Siri узнает")
    yard.putBack(gone)
    check(yard.rooms[0].plants.map(\.id) == bedroom,
          "вернулось ровно на своё место")
    yard.putBack(gone)
    check(yard.rooms[0].plants.filter { $0.id == "tapok" }.count == 1,
          "второй раз не встаёт")
    let lone = yard.remove("murzik")!
    yard.deleteRoom("Кухня")
    yard.putBack(lone)
    check(yard.rooms.map(\.name) == ["Спальня", "Гостиная", "Кухня"],
          "комнату удалили, пока шёл отсчёт, — она заводится там, где стояла")
    check(yard.rooms[2].plants.map(\.id) == ["murzik"],
          "и в ней — вернувшееся растение")
    check(yard.remove("никого-нет") == nil, "чужой номер убрать нельзя")
}

print("комнаты:")
do {
    let yard = Garden(first: Seed.state)
    yard.rooms = Seed.rooms
    check(yard.addRoom("  Балкон "), "новая комната заводится")
    check(yard.rooms.last?.name == "Балкон"
          && yard.rooms.last?.plants.isEmpty == true,
          "пустой и с обрезанным именем")
    check(!yard.addRoom("балкон"), "занятое имя не годится — без оглядки на регистр")
    check(!yard.addRoom("   "), "пустое тоже")
    check(yard.renameRoom("Балкон", to: "Лоджия"), "переименовать можно")
    check(!yard.renameRoom("Лоджия", to: "кухня"), "в чужое имя — нельзя")
    check(yard.renameRoom("Лоджия", to: "Лоджия"), "своё имя заново — не ошибка")
    check(!yard.renameRoom("Лоджия", to: " "), "в пустое — нельзя")
    check(!yard.renameRoom("Чулан", to: "Кладовка"), "несуществующую — тоже")
    yard.moveRooms(from: IndexSet(integer: 3), to: 0)
    check(yard.rooms.map(\.name) == ["Лоджия", "Спальня", "Гостиная", "Кухня"],
          "последняя встала первой")
    yard.moveRooms(from: IndexSet(integer: 0), to: 4)
    check(yard.rooms.map(\.name) == ["Спальня", "Гостиная", "Кухня", "Лоджия"],
          "и обратно в конец — как в списке iOS")
    yard.moveRooms(from: IndexSet([0, 2]), to: 4)
    check(yard.rooms.map(\.name) == ["Гостиная", "Лоджия", "Спальня", "Кухня"],
          "две разом — в том же порядке, в каком стояли")
    yard.relocate("baksik", to: "Лоджия")
    check(yard.roomName(of: "baksik") == "Лоджия"
          && yard.rooms[1].plants.map(\.id) == ["baksik"],
          "переехал — в новую комнату")
    let before = yard.rooms.map { $0.plants.map(\.id) }
    yard.relocate("baksik", to: "Лоджия")
    check(yard.rooms.map { $0.plants.map(\.id) } == before,
          "в свою же комнату — ничего не меняется")
    yard.relocate("pr", to: "Чердак")
    check(yard.rooms.last?.name == "Чердак"
          && yard.rooms.last?.plants.map(\.id) == ["pr"],
          "в новую — комната заводится")
    let count = yard.plantCount
    yard.deleteRoom("Кухня")
    check(!yard.rooms.contains { $0.name == "Кухня" }
          && yard.plantCount == count - 11,
          "удалённая комната уносит свои растения")
}

print("порядок растений:")
do {
    let bedroom = Seed.rooms[0].plants
    check(Settings.Order.manual.arrange(bedroom).map(\.id) == bedroom.map(\.id),
          "вручную — как расставили")
    check(Settings.Order.thirsty.arrange(bedroom).map(\.id)
          == ["boris", "pr", "kompot", "vasilisa", "shuba", "tapok",
              "shnurok", "baksik"],
          "сначала сухие — по сроку полива, а не по процентам")
    check(Settings.Order.name.arrange(bedroom).map(\.name)
          == ["Баксик", "Борис", "Василиса", "Компот", "Пр", "Тапок",
              "Шнурок", "Шуба"],
          "по имени — по алфавиту")
    check(Settings.Order.newest.arrange(bedroom).map(\.id)
          == ["shuba", "kompot", "tapok", "vasilisa", "pr", "shnurok",
              "baksik", "boris"],
          "сначала новые — по дню посадки")
    let day = DateComponents(year: 2025, month: 1, day: 1)
    let twins = [
        Plant(id: "a", name: "Б", species: "", moisture: 0.5,
              dryingDays: 4, addedOn: day),
        Plant(id: "b", name: "А", species: "", moisture: 0.25,
              dryingDays: 8, addedOn: day),
    ]
    check(Settings.Order.thirsty.arrange(twins).map(\.id) == ["b", "a"],
          "равные сроки — по имени")
    check(Settings.Order.newest.arrange(twins).map(\.id) == ["a", "b"],
          "и равные дни посадки тоже")
    check(Settings.Order.name.arrange(twins).map(\.id) == ["b", "a"],
          "а по имени — всё-таки по имени")
}

print("журнал растения:")
do {
    var moscow = Calendar(identifier: .gregorian)
    moscow.timeZone = TimeZone(identifier: "Europe/Moscow")!
    func at(_ day: Int, _ hour: Int, _ minute: Int,
            month: Int = 9, year: Int = 2026) -> Date {
        moscow.date(from: DateComponents(year: year, month: month, day: day,
                                         hour: hour, minute: minute))!
    }
    let now = at(23, 15, 30)
    check(Diary.label(at(23, 14, 5), now: now, calendar: moscow),
          "Сегодня, 14:05", "сегодня")
    check(Diary.label(at(22, 9, 12), now: now, calendar: moscow),
          "Вчера, 9:12", "вчера — и часы без нуля впереди")
    check(Diary.label(at(22, 0, 0), now: now, calendar: moscow),
          "Вчера, 0:00", "полночь")
    check(Diary.label(at(20, 18, 40), now: now, calendar: moscow),
          "20 сентября, 18:40", "в этом году — без года")
    check(Diary.label(at(2, 7, 0, month: 11, year: 2025), now: now,
                      calendar: moscow),
          "2 ноября 2025\u{202F}г., 7:00", "в прошлом году — с годом")
    let log = [
        Watering(plant: "x", when: at(20, 12, 0)),
        Watering(plant: "y", when: at(21, 12, 0)),
        Watering(plant: "x", when: at(23, 12, 0)),
        Watering(plant: "x", when: at(22, 0, 0)),
    ]
    let diary = Diary.of(log, plant: "x")
    check(diary.entries == [at(23, 12, 0), at(22, 0, 0), at(20, 12, 0)],
          "только его поливы, от свежего к давнему")
    check(diary.total == 3, "всего три")
    check(diary.average == 1.5 * 86_400, "в среднем — раз в полтора дня")
    check(Diary.of(log, plant: "y").average == nil,
          "из одного полива среднего не посчитать")
    check(Diary.rhythm(30), "чаще раза в минуту", "совсем часто")
    check(Diary.rhythm(60), "раз в минуту", "минута")
    check(Diary.rhythm(20 * 60), "раз в 20 минут", "минуты")
    check(Diary.rhythm(3 * 60), "раз в 3 минуты", "три минуты")
    check(Diary.rhythm(3_600), "раз в час", "час")
    check(Diary.rhythm(5 * 3_600), "раз в 5 часов", "часы")
    check(Diary.rhythm(2 * 3_600), "раз в 2 часа", "два часа")
    check(Diary.rhythm(1.2 * 86_400), "раз в день", "день")
    check(Diary.rhythm(1.5 * 86_400), "раз в 2 дня", "полтора дня — уже два")
    check(Diary.rhythm(5 * 86_400), "раз в 5 дней", "дни")
    // Линия высыхания: срок двое суток, окно — десять суток.
    let stretch = Season.stretch
    Season.stretch = 1
    defer { Season.stretch = stretch }
    let sprout = plantNamed("x", moisture: 0, dryingDays: 2)
    let pours = [
        Watering(plant: "x", when: at(10, 12, 0)),
        Watering(plant: "x", when: at(15, 12, 0), left: 0),
        Watering(plant: "x", when: at(16, 12, 0)),
        Watering(plant: "y", when: at(17, 12, 0)),
    ]
    let line = Diary.curve(pours, plant: sprout, now: now)
    check(line.map { round2($0.level) }
          == ["0.00", "0.00", "1.00", "0.50", "1.00", "0.00", "0.00"],
          "пила: с дна — полив, полдня — половина, потом сухо до сих пор")
    check(line.first?.when == at(13, 15, 30),
          "начало — ровно десять суток назад, по давнему поливу")
    check(line.filter(\.poured).map(\.when) == [at(15, 12, 0), at(16, 12, 0)],
          "капли — на поливах этого растения")
    check(line[5].when == at(18, 12, 0), "досуха — через двое суток")
    check(line.last?.when == now, "последняя точка — сейчас")
    check(Diary.curve([], plant: sprout, now: now).isEmpty,
          "без поливов линии нет")
}

print("кого полить сегодня:")
do {
    let due = MoistureStatus.needsWater(in: Seed.rooms)
    check(Array(due.prefix(3)).map(\.id) == ["sumka", "kefir", "boris"],
          "те, у кого на карточке «сегодня», — от самого сухого")
    check(due.allSatisfy { $0.wateringLabel == "Полить сегодня" }
          && Seed.rooms.flatMap(\.plants).filter {
              $0.wateringLabel == "Полить сегодня"
          }.count == due.count,
          "«Полить сегодня» на карточке — ровно у этого набора")
    check(Seed.dueLine(Array(due.prefix(3))),
          "Сегодня ждут воды Сумка, Кефир и Борис.",
          "три имени")
    check(Seed.dueLine(Array(due.prefix(2))), "Сегодня ждут воды Сумка и Кефир.",
          "два имени")
    check(Seed.dueLine(Array(due.prefix(1))), "Сегодня ждёт воды Сумка.",
          "одно — и глагол в единственном")
    check(Seed.dueLine([]), "Сегодня поливать никого не нужно.", "никого")
    check(Seed.dueLine(Array(Seed.rooms[0].plants.prefix(7))),
          "Сегодня ждут воды Баксик, Пр, Тапок, Борис и ещё 3 растения.",
          "больше пяти — остальные числом")
}

print("растение по сказанному:")
do {
    func heard(_ phrase: String) -> [String] {
        Seed.spoken(phrase, in: Seed.rooms).map(\.id)
    }
    check(heard("Баксика") == ["baksik", "baksik-2"],
          "«Баксика» — оба Баксика, выбирать спросит Siri")
    check(heard("Василису") == ["vasilisa"], "«Василису»")
    check(heard("Соню") == ["sonya"], "«Соню»")
    check(heard("Петровича") == ["petrovich"], "«Петровича»")
    check(heard("полей грушу") == ["grusha"], "кличка внутри фразы")
    check(heard("Пр") == ["pr"], "короткая кличка — как есть")
    check(heard("снег") == ["sneg"], "несклоняемое — тоже")
    check(heard("").isEmpty && heard("   ").isEmpty, "пустое — никого")
}

print("новый срок полива:")
do {
    var fern = plant(moisture: 4.0 / 7, dryingDays: 7)
    fern.retime(14)
    check(round2(fern.moisture), round2(11.0 / 14),
          "сохло три дня из недели — из двух недель остаётся одиннадцать")
    check("\(fern.daysUntilWatering)", "11", "срок на карточке тоже")
    var cactus = plant(moisture: 0, dryingDays: 7)
    cactus.retime(28)
    check(round2(cactus.moisture), "0.75", "сухой при месячном сроке — не сухой")
    var basil = plant(moisture: 0.5, dryingDays: 10)
    basil.retime(4)
    check(round2(basil.moisture), "0.00", "короче, чем уже сохло, — досуха")
    var same = plant(moisture: 0.3, dryingDays: 7)
    same.retime(7)
    same.retime(0)
    check(round2(same.moisture) == "0.30" && same.dryingDays == 7,
          "тот же или нулевой срок ничего не меняет")
}

print("сроки в настройках растения:")
do {
    check(Species.periodLabel(7), "Раз в 7 дней", "целое")
    check(Species.periodLabel(3), "Раз в 3 дня", "целое, «дня»")
    check(Species.periodLabel(6.5), "Раз в 6,5 дня", "дробное")
    check(Species.periodLabel(10.4), "Раз в 10,4 дня", "дробное больше десяти")
    check(Species.usual(for: " кактус ") == 30, "обычный срок вида")
    check(Species.usual(for: "Баобаб") == nil, "незнакомый вид — без срока")
}

print("настройки растения:")
do {
    let garden = Garden(first: Seed.state)
    let roster = garden.roster
    garden.tune("baksik", name: "  Бакс ", species: "Роза", dryingDays: 18)
    let bax = garden.plant(id: "baksik")!
    check(bax.name, "Бакс", "кличка обрезается")
    check(bax.species, "Роза", "вид сменился")
    check(bax.dryingDays == 18, "срок сменился")
    check(garden.roster > roster, "новую кличку узнает и Siri")
    garden.tune("baksik", name: " ", species: "", dryingDays: 18)
    let kept = garden.plant(id: "baksik")!
    check(kept.name == "Бакс" && kept.species == "Роза",
          "пустые кличка и вид остаются прежними")
}

print("заметки:")
do {
    let garden = Garden(first: Seed.state)
    garden.note("pr", "  Пересадил в мае.\nУдобрять раз в месяц.  \n")
    check(garden.plant(id: "pr")!.note ?? "",
          "Пересадил в мае.\nУдобрять раз в месяц.", "обрезается по краям")
    check(garden.search("удобрять").map(\.id) == ["pr"],
          "поиск находит и по заметке")
    garden.note("pr", "   ")
    check(garden.plant(id: "pr")!.note == nil, "пустая — стёрта")
    var noted = Seed.rooms[0].plants[0]
    noted.note = "Любит свет"
    let file = try! JSONEncoder().encode(noted)
    let back = try! JSONDecoder().decode(Plant.self, from: file)
    check(back.note ?? "", "Любит свет", "заметка переживает запуск")
}

print("отмена полива:")
do {
    let garden = Garden(first: Seed.state)
    let before = garden.plant(id: "sumka")!.moisture
    let count = garden.log.count
    let moment = Date()
    let pour = garden.water("sumka", at: moment, anyway: true)!
    check(round2(pour.moisture), round2(before), "полив помнит, что было")
    check(pour.name, "Сумка", "и кличку — для плашки")
    garden.advance(to: Date().addingTimeInterval(2))
    let dried = 1 - garden.plant(id: "sumka")!.moisture
    garden.unwater(pour)
    check(round2(garden.plant(id: "sumka")!.moisture),
          round2(max(0, before - dried)),
          "влажность прежняя, за вычетом высохшего за отсчёт")
    check(garden.log.count == count, "запись ушла из журнала")
    check(garden.water("нет такого") == nil, "чужой номер не поливается")
    check(garden.log.count == count, "и в журнал не пишется")

    let first = Watering(plant: "pr", when: moment.addingTimeInterval(-20 * 60))
    garden.water("pr", at: first.when, anyway: true)
    garden.water("pr", at: moment, anyway: true)
    let twice = garden.log.count
    garden.water("pr", at: moment.addingTimeInterval(5 * 60), anyway: true)
    check(garden.log.count == twice,
          "полили снова через пять минут — та же запись")
    garden.unwater(Pour(plant: "pr", name: "pr", moisture: 1,
                        when: moment.addingTimeInterval(5 * 60)))
    check(garden.log.count == twice, "и её отмена прежнюю не трогает")
    let later = moment.addingTimeInterval(86_400)
    garden.forget(first, now: later)
    check(Diary.of(garden.log, plant: "pr").entries == [moment],
          "ошибочная запись стёрта из истории, другая осталась")
    let period = garden.plant(id: "pr")!.period
    check(abs(garden.plant(id: "pr")!.moisture - max(0, 1 - 1 / period)) < 1e-9,
          "влажность — по оставшемуся поливу")
}

/// Доля граней, чей обход согласен с нормалями вершин, и всё ли в сетке
/// конечно, единично и в своих границах.
func sound(_ mesh: Mesh3D) -> (agree: Double, intact: Bool) {
    var agree = 0
    var faces = 0
    for face in stride(from: 0, to: mesh.indices.count, by: 3) {
        let a = Int(mesh.indices[face])
        let b = Int(mesh.indices[face + 1])
        let c = Int(mesh.indices[face + 2])
        let normal = (mesh.positions[b] - mesh.positions[a])
            .crossed(mesh.positions[c] - mesh.positions[a])
        guard normal.size > 1e-12 else { continue }
        faces += 1
        let average = mesh.normals[a] + mesh.normals[b] + mesh.normals[c]
        if normal.dotted(average) > 0 { agree += 1 }
    }
    let intact = mesh.indices.count % 3 == 0
        && mesh.normals.count == mesh.positions.count
        && mesh.uvs.count == mesh.positions.count
        && mesh.indices.allSatisfy { Int($0) < mesh.positions.count }
        && mesh.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite
            && $0.z.isFinite }
        && mesh.normals.allSatisfy { abs($0.size - 1) < 1e-3 }
        && mesh.uvs.allSatisfy { $0.x.isFinite && $0.y.isFinite }
    return (faces == 0 ? 1 : Double(agree) / Double(faces), intact)
}

print("объёмные формы: сетки целы и смотрят наружу:")
do {
    let shapes: [(String, Mesh3D)] = [
        ("горшок", Sculpt.lathe(Grower.profile(.classic), segments: 48)),
        ("лист", Sculpt.card(length: 0.1, width: 0.07,
                             bend: Sculpt.Bend(arch: 0.2, fold: 0.2, wave: 0.02),
                             hug: { Leafart.half(.heart, $0) })),
        ("мясистый лист", Sculpt.fleshy(length: 0.1, width: 0.03,
                                        thickness: 0.01, arch: 0.1) {
            pow(sin(Float.pi * pow($0, 0.5)), 1.3)
        }),
        ("стебель", Sculpt.tube([Vec3(0, 0, 0), Vec3(0.02, 0.05, 0),
                                 Vec3(0.03, 0.1, 0.01)], sides: 6) { _ in 0.004 }),
        ("шарик", Sculpt.ball(radius: 0.01)),
        ("колючка", Sculpt.spike(radius: 0.001, height: 0.01)),
        ("кольцо", Sculpt.arc(inner: 0.1, outer: 0.11, sweep: 0.6)),
        ("лейка", WateringCan.mesh),
    ]
    for (name, mesh) in shapes {
        let (agree, intact) = sound(mesh)
        check(intact && agree > 0.97, "\(name): сетка цела, грани наружу")
    }
    let pot = Sculpt.lathe(Grower.profile(.classic), segments: 48)
    let wall = pot.positions.indices.first {
        let p = pot.positions[$0]
        return abs(p.y - 0.062) < 0.005 && (p.x * p.x + p.z * p.z) > 0.004
    }!
    check(pot.normals[wall].x * pot.positions[wall].x
          + pot.normals[wall].z * pot.positions[wall].z > 0,
          "стенка горшка светится снаружи")
    check(Sculpt.arc(inner: 0.1, outer: 0.11, sweep: 0).isEmpty,
          "пустое кольцо — пустая сетка")
    let spun = Vec3(1, 0, 0).turned(around: Vec3(0, 1, 0), by: Float.pi / 2)
    check(round2(Double(spun.z)), "-1.00",
          "поворот по правой руке, как у simd_quatf")
    let leaf = Sculpt.card(length: 0.1, width: 0.06, bend: Sculpt.Bend())
    let tangents = leaf.tangents()
    check(zip(tangents, leaf.normals).allSatisfy {
        abs($0.size - 1) < 1e-3 && abs($0.dotted($1)) < 1e-3
    }, "касательные единичные и лежат в плоскости листа")
    let pose = Pose(base: Vec3(1, 0, 0), yaw: Float.pi / 2, rise: 0.3, size: 2)
    check(abs(pose.place(Vec3(0, 0, 0)).x - 1) < 1e-6,
          "поза: начало детали встаёт в точку крепления")
}

print("текстуры рисуются своими руками:")
do {
    var square = Picture(width: 20, height: 20)
    square.fill([SIMD2(0.25, 0.25), SIMD2(0.75, 0.25), SIMD2(0.75, 0.75),
                 SIMD2(0.25, 0.75)], Ink(1, 0, 0, 1))
    check(abs(square.opaque - 0.25) < 0.01, "квадрат в четверть — четверть закрашена")
    check(square.ink(at: 10, 10).x > 0.99 && square.ink(at: 1, 1).w == 0,
          "внутри красное, снаружи пусто")
    var disc = Picture(width: 100, height: 100)
    disc.disc(SIMD2(0.5, 0.5), radius: 0.3, Ink(0, 1, 0, 1))
    check(abs(disc.opaque - Float.pi * 0.09) < 0.02, "круг — пи эр квадрат")
    disc.disc(SIMD2(0.5, 0.5), radius: 0.1, Ink(0, 0, 0, 1), blend: .erase)
    check(disc.ink(at: 50, 50).w < 0.01, "стирание оставляет дыру")
    let flat = Relief(width: 8, height: 8).normals(strength: 5)
    let middle = flat.ink(at: 4, 4)
    check(abs(middle.x - 0.5) < 0.01 && abs(middle.z - 1) < 0.01,
          "ровный рельеф — нормаль прямо вверх")
    var hill = Relief(width: 32, height: 32)
    hill.stroke([SIMD2(0.5, 0), SIMD2(0.5, 1)], width: { _ in 0.2 }, by: 1)
    let slope = hill.normals(strength: 5).ink(at: 12, 16)
    check(slope.x < 0.45, "слева от гребня нормаль смотрит влево")
    var tile = Picture(width: 64, height: 8)
    tile.shade { uv, _ in
        let n = Noise.fractal(uv.x, uv.y, cells: 4, seed: 3)
        return Ink(n, n, n, 1)
    }
    check(abs(tile.ink(at: 0, 4).x - tile.ink(at: 63, 4).x) < 0.1,
          "шум сходится на шве горшка")

    let monstera = LeafLook(outline: .heart, aspect: 0.9, veins: .pinnate(7),
                            base: Channels(34, 104, 50), slits: 6, holes: 4)
    var whole = monstera
    whole.slits = 0
    whole.holes = 0
    let cut = Leafart.leaf(monstera, seed: 1, height: 256)
    let solid = Leafart.leaf(whole, seed: 1, height: 256)
    check(solid.color.opaque > 0.35 && solid.color.opaque < 0.85,
          "лист занимает свою долю картинки: \(solid.color.opaque)")
    check(cut.color.opaque < solid.color.opaque - 0.03,
          "прорези и окошки монстеры — настоящие дыры")
    check(cut.normal.width == cut.color.width / 2, "рельеф вдвое мельче цвета")
    let fern = Leafart.frond(Channels(66, 136, 58), seed: 2)
    check(fern.opaque > 0.2 && fern.opaque < 0.8, "вайя — перышки, а не заливка")
}

print("готовые виды в объёме:")
do {
    check(Preset.of("Монстера") == .monstera, "монстера")
    check(Preset.of("Каменная роза") == .echeveria, "каменная роза — суккулент")
    check(Preset.of("Розмарин") == .rosemary, "розмарин — свой, хоть и с «роз»")
    check(Preset.of("Роза") == .rose, "роза — своя модель")
    check(Preset.of("Розы чайные") == .rose, "и во множественном числе")
    check(Preset.of("Тюльпан") == .tulip, "тюльпан")
    check(Preset.of("Лилия") == .lily, "лилия")
    check(Preset.of("Хойя карноза") == .hoya, "хойя — не плющ")
    check(Preset.of("Мята перечная") == .mint, "мята — не просто травы")
    check(Preset.of("Каланхоэ Блоссфельда") == .kalanchoe,
          "каланхоэ — не толстянка")
    check(Preset.of("Лимон") == .citrus, "лимон — дерево с плодами")
    check(Preset.of("Опунция") == .opuntia && Preset.of("Юкка") == .yucca
            && Preset.of("Калатея") == .calathea
            && Preset.of("Алоказия") == .alocasia,
          "новые виды узнаются по названию")
    check(Preset.of("Баобаб") == .spathiphyllum, "незнакомый — спатифиллум")
    check(Preset.of("Monstera deliciosa") == .monstera, "латинское имя")
    check(Preset.of("Snake plant") == .sansevieria, "английское название")
    check(Preset.of("Peace lily") == .spathiphyllum,
          "«peace lily» — спатифиллум, а не лилия")
    check(Preset.of("Rosemary") == .rosemary, "rosemary — не роза")
    check(Preset.of("Sunflower") == .sunflower, "sunflower — не просто flower")
    check(Preset.of("Kaktus") == .cactus, "кактус по-немецки и по-польски")
    check(Preset.allCases.allSatisfy { Preset.of($0.title) == $0 },
          "своё же название каждый вид узнаёт")
    check(Preset.allCases.count == 37, "готовых видов — тридцать семь")
    let species = Set(Seed.rooms.flatMap(\.plants).map(\.species))
    check(species.allSatisfy { name in
        Preset.allCases.contains(Preset.of(name))
    }, "каждый вид сада сводится к одному из готовых")

    // Готовые модели лежат в приложении — выращенные tool/make_stock.py.
    // Рецепт поменялся, а их не пересобрали — телефон показал бы прежние.
    let summary = (try? Data(contentsOf: URL(
        fileURLWithPath: "tool/stock-models/manifest.json")))
        .flatMap { try? JSONSerialization.jsonObject(with: $0) }
        as? [String: Any]
    let bundled = Dictionary(
        ((summary?["kits"] as? [[String: Any]]) ?? []).compactMap { row in
            (row["preset"] as? String).map { ($0, row) }
        }, uniquingKeysWith: { first, _ in first })
    check(summary?["version"] as? Int == Int(Kit.version),
          "готовые модели — той же версии, что и сборка")
    var stale: [String] = []
    var slow: [String] = []
    var odd: [String] = []
    var total = 0
    for preset in Preset.allCases {
        let started = Date()
        let kit = Botany.grow(.stock(preset), species: preset.title)
        let spent = Date().timeIntervalSince(started)
        total += kit.triangles
        let row = bundled[preset.rawValue]
        let file = "ios-native/Sprout/Assets.xcassets/Stock/stock-"
            + "\(preset.rawValue).dataset/stock-\(preset.rawValue).kit"
        if row?["triangles"] as? Int != kit.triangles
            || row?["pieces"] as? Int != kit.pieces.count
            || row?["pictures"] as? Int != kit.pictures.count
            || !FileManager.default.fileExists(atPath: file) {
            stale.append(preset.rawValue)
        }
        if spent > 1.5 { slow.append("\(preset) \(round2(spent)) с") }
        let meshes = kit.meshes.map(sound)
        let broken = meshes.filter { !$0.intact || $0.agree < 0.9 }.count
        let indexed = kit.pieces.allSatisfy {
            $0.mesh < kit.meshes.count && $0.look < kit.looks.count
        } && kit.looks.allSatisfy {
            ($0.color ?? 0) < kit.pictures.count
                && ($0.normal ?? 0) < kit.pictures.count
        }
        if broken > 0 || !indexed || kit.triangles < 8_000
            || kit.triangles > 400_000 || kit.height < 0.14
            || kit.height > 0.75 || kit.spread > 0.45 {
            odd.append("\(preset): треугольников \(kit.triangles), высота "
                + "\(round2(Double(kit.height))), размах "
                + "\(round2(Double(kit.spread))), битых сеток \(broken)")
        }
        print("    \(preset.title): \(kit.triangles) треугольников, "
              + "\(kit.pieces.count) деталей, \(kit.pictures.count) картинок, "
              + "\(round2(spent)) с")
    }
    check(stale.isEmpty,
          "готовые модели в приложении свежие — иначе tool/make_stock.py: "
              + "\(stale)")
    check(bundled.count == Preset.allCases.count,
          "и лишних среди них нет")
    check(odd.isEmpty, "каждый вид вырастает целым и в разумных размерах: \(odd)")
    check(slow.isEmpty, "и быстро: \(slow)")
    let kinds = Preset.allCases.count
    check(total > kinds * 15_000,
          "и детально: в среднем \(total / kinds) треугольников")

    // Роза — свой рецепт внутри цветущего куста: спираль лепестков.
    let rose = Botany.grow(.stock("Роза"), species: "Роза")
    let geranium = Botany.grow(.stock(.pelargonium), species: "Пеларгония")
    check(rose != geranium, "роза вырастает розой, а не пеларгонией")
    check(rose.meshes.map(sound).allSatisfy { $0.intact && $0.agree >= 0.9 }
          && rose.triangles >= 8_000 && rose.triangles <= 400_000
          && rose.height >= 0.14 && rose.height <= 0.75 && rose.spread <= 0.45,
          "и целой: \(rose.triangles) треугольников, высота "
              + "\(round2(Double(rose.height)))")
    // Цветок — не один круг лепестков: у каждого цветущего вида есть
    // тычинки или пыльники — детали цветка, которые не вянут и не вырезаны.
    for preset in [Preset.orchid, .violet, .begonia, .pelargonium, .tulip,
                   .lily, .chrysanthemum, .kalanchoe, .citrus, .hoya] {
        let kit = Botany.grow(.stock(preset), species: preset.title)
        let petals = Set(kit.pieces.filter {
            kit.looks[$0.look].cutout && !kit.looks[$0.look].wilts
        }.map(\.mesh))
        let solid = kit.pieces.filter {
            !kit.looks[$0.look].cutout && !kit.looks[$0.look].wilts
                && kit.looks[$0.look].color == nil
        }
        check(petals.count >= 1 && solid.count > petals.count,
              "у цветов «\(preset.title)» есть серединка и тычинки")
    }

    let one = Botany.grow(.stock("Монстера"), species: "Монстера")
    let again = Botany.grow(.stock("Монстера"), species: "Монстера")
    check(one == again, "один чертёж — одна и та же модель")
    let traits = Traits(leaf: Channels(90, 160, 60), variegation: nil,
                        flower: Channels(250, 200, 40), pot: Channels(40, 40, 44),
                        density: 1.3, stretch: 1.2)
    let mine = Botany.grow(Blueprint(preset: .monstera, traits: traits,
                                     seed: "мой"), species: "Монстера")
    check(mine.pieces.count > one.pieces.count, "густая листва со снимка — гуще")
    check(mine.height > one.height, "вытянутая со снимка — выше")

    let file = one.encoded()
    check(Kit(file) == one, "модель переживает файл: \(file.count / 1024) КБ")
    check(Kit(file.prefix(100)) == nil, "обрезанный файл — нет модели, а не падение")
    var foreign = file
    foreign[4] = 99
    check(Kit(foreign) == nil, "файл другой версии не читается")

    let stock = Blueprint.stock("Монстера")
    check(stock.traits == nil && stock.preset == .monstera, "готовая модель вида")
    check(Blueprint.stock("Кактус").fingerprint != stock.fingerprint,
          "у разных чертежей разные имена файлов")
}

print("снимок для модели:")
do {
    /// Горшок терракотой внизу, зелёная листва сверху, красные цветы и
    /// шахматная рябь листьев — чтобы снимок был резким.
    func photo(blur: Int = 0, dark: Bool = false) -> [UInt8] {
        let size = 96
        var pixels = [UInt8](repeating: 235, count: size * size * 4)
        for y in 0 ..< size {
            for x in 0 ..< size {
                let at = (y * size + x) * 4
                var color: (UInt8, UInt8, UInt8) = (235, 235, 235)
                let dx = x - size / 2
                if y > 64 && abs(dx) < 22 {
                    color = (190, 100, 64)
                } else if y > 12 && y <= 64 && abs(dx) < 34 {
                    let ripple = (x / 3 + y / 3) % 2 == 0
                    color = ripple ? (46, 128, 52) : (70, 160, 70)
                    if (x - 30) * (x - 30) + (y - 24) * (y - 24) < 30 {
                        color = (220, 30, 50)
                    }
                }
                if dark { color = (color.0 / 12, color.1 / 12, color.2 / 12) }
                pixels[at] = color.0
                pixels[at + 1] = color.1
                pixels[at + 2] = color.2
                pixels[at + 3] = 255
            }
        }
        guard blur > 0 else { return pixels }
        var out = pixels
        for y in 0 ..< size {
            for x in 0 ..< size {
                for channel in 0 ..< 3 {
                    var sum = 0
                    var count = 0
                    for yy in max(y - blur, 0) ... min(y + blur, size - 1) {
                        for xx in max(x - blur, 0) ... min(x + blur, size - 1) {
                            sum += Int(pixels[(yy * size + xx) * 4 + channel])
                            count += 1
                        }
                    }
                    out[(y * size + x) * 4 + channel] = UInt8(sum / count)
                }
            }
        }
        return out
    }
    var mask = [UInt8](repeating: 0, count: 96 * 96)
    for y in 12 ..< 96 {
        for x in 0 ..< 96 where abs(x - 48) < 34 { mask[y * 96 + x] = 255 }
    }
    let sharp = Sample.read(rgba: photo(), mask: mask, width: 96, height: 96)
    check(sharp.verdict == .fine, "резкий снимок годится")
    if let traits = sharp.traits {
        check(traits.leaf.green > traits.leaf.red + 40, "лист зелёный")
        check((traits.pot?.red ?? 0) > 150, "горшок терракотовый")
        check((traits.flower?.red ?? 0) > 180
              && (traits.flower?.green ?? 255) < 90, "цветы красные")
        check(traits.density >= 0.75 && traits.density <= 1.35
              && traits.stretch >= 0.8 && traits.stretch <= 1.3,
              "густота и вытянутость в своих границах")
    } else {
        check(false, "черты сняты")
    }
    let blurry = Sample.read(rgba: photo(blur: 4), mask: mask, width: 96,
                             height: 96)
    check(blurry.verdict == .blurry && blurry.traits == nil,
          "мыльный — готовая модель")
    check(Sample.read(rgba: photo(dark: true), mask: mask, width: 96,
                      height: 96).verdict == .dark, "тёмный — тоже")
    let gray = [UInt8](repeating: 128, count: 96 * 96 * 4)
    check(Sample.read(rgba: gray, mask: nil, width: 96, height: 96).traits == nil,
          "на сером растения нет")
    check(Sample.read(rgba: photo(), mask: nil, width: 96, height: 96)
          .verdict == .fine, "без маски — середина кадра")
}

print("растение носит свой чертёж:")
do {
    let traits = Traits(leaf: Channels(90, 160, 60), variegation: nil,
                        flower: nil, pot: nil, density: 1, stretch: 1)
    let planted = Plant.new(name: "Новый", species: "Фикус", dryingDays: 7,
                            traits: traits, id: "новый-1")
    check(planted.plan?.seed == "новый-1" && planted.plan?.preset == .ficus,
          "по снимку — чертёж с зерном из номера")
    check(Plant.new(name: "Без", species: "Фикус", dryingDays: 7).plan == nil,
          "без снимка чертежа нет")
    check(Plant.new(name: "Без", species: "Фикус", dryingDays: 7)
          .blueprint == .stock("Фикус"), "и растёт готовая модель вида")
    let file = try! JSONEncoder().encode(planted)
    check(try! JSONDecoder().decode(Plant.self, from: file).plan == planted.plan,
          "чертёж переживает запуск")
    let garden = Garden(first: Seed.state)
    garden.add(planted, to: "Кабинет")
    garden.tune("новый-1", name: "Новый", species: "Кактус", dryingDays: 7)
    let changed = garden.plant(id: "новый-1")!.plan
    check(changed?.preset == .cactus && changed?.traits == traits,
          "сменили вид — меняется модель, черты со снимка остаются")
}

print("объёмное растение живёт влажностью:")
do {
    check(Greenhouse.sag(1) == 0 && Greenhouse.sag(0.5) == 0,
          "политое не никнет")
    check(Greenhouse.sag(0) == 1, "сухое никнет до конца")
    var steady = true
    var last: Float = -1
    for step in 0 ... 20 {
        let now = Greenhouse.sag(1 - Double(step) / 20)
        if now < last { steady = false }
        last = now
    }
    check(steady, "и никнет всё сильнее, без скачков назад")
    check(Greenhouse.wilt(0.5) == 0 && round2(Greenhouse.wilt(0)) == "0.70",
          "желтеет с порога тревоги и не до конца")
    check(Greenhouse.wetTint(1) == Greenhouse.wetShade, "политая земля тёмная")
    check(Greenhouse.wetTint(0) == Channels(255, 255, 255), "сухая — как нарисована")
    check(Greenhouse.wither(1) == 0 && Greenhouse.wither(0.5) == 0,
          "политый лист не вянет")
    check(Greenhouse.wither(0) == 1, "сухой — до конца")
    check(Greenhouse.wither(0.3) > 0 && Greenhouse.wither(0.3) < 1,
          "между ними — ступенью")
    let green = Picture(width: 2, height: 2, fill: Ink(0.2, 0.55, 0.22, 1))
    let dry = green.withered(1).ink(at: 0, 0)
    check(dry.x > dry.z && dry.x > 0.3 && dry.w == 1,
          "увядший рисунок — в солому, прозрачность та же")
    check(Greenhouse.ringColor(0.8) == Greenhouse.calmRing, "кольцо голубое")
    check(Greenhouse.ringColor(0.05).red > 250, "у сухого — красное")
    check(Greenhouse.unfurl(0) == 0 && Greenhouse.unfurl(1) == 1,
          "появление от нуля до единицы")
    let peak = (0 ... 100).map { Greenhouse.unfurl(Double($0) / 100) }.max()!
    check(peak > 1.05 && peak < 1.15, "с перелётом, но небольшим")
}

print("полив лейкой:")
do {
    check(Pouring.pose(at: 0).size == 0, "лейка появляется из ничего")
    let middle = Pouring.pose(at: Pouring.arrive + Pouring.tiltIn + 1)
    check(middle.emit && middle.tilt == Pouring.angle, "в середине льёт")
    check(Pouring.pose(at: Pouring.total).size == 0, "и улетает")
    var jumps = 0
    var previous = Pouring.pose(at: 0)
    for step in 1 ... 1_000 {
        let now = Pouring.pose(at: Pouring.total * Double(step) / 1_000)
        if abs(now.tilt - previous.tilt) > 0.1
            || abs(now.travel - previous.travel) > 0.1 { jumps += 1 }
        previous = now
    }
    check(jumps == 0, "без рывков")

    var generator = Seeded("полив")
    for (scale, clearance) in [(Float(0.35), Pouring.lowest),
                               (1, Pouring.lowest), (2.5, Pouring.lowest),
                               (1, Pouring.clearance(over: 0.45))] {
        let origin = Pouring.origin(scale: scale, clearance: clearance)
        let tip = Pouring.spout(from: origin, tilt: Pouring.angle,
                                scale: scale)
        let want = Pouring.tip(scale: scale, clearance: clearance)
        check(abs(tip.x - want.x) < 1e-5 && abs(tip.y - want.y) < 1e-5,
              "кончик носика там, где задумано (размер \(scale))")
        var inside = 0
        let floor = Greenhouse.soil * scale
        for _ in 0 ..< 300 {
            let launch = Pouring.launch(scale: scale)
                * Float.random(in: 0.94 ... 1.06, using: &generator)
            let side = Float.random(in: -0.03 ... 0.03, using: &generator)
                * Pouring.speed * scale.squareRoot()
            var drop = Droplet(
                position: Vec3(tip.x, tip.y,
                               Float.random(in: -0.004 ... 0.004,
                                            using: &generator) * scale),
                velocity: Vec3(launch.x, launch.y, side))
            while drop.position.y > floor && drop.age < 3 { drop.fall(1 / 240) }
            let reach = (drop.position.x * drop.position.x
                + drop.position.z * drop.position.z).squareRoot()
            if reach < Greenhouse.potInner * scale * 0.85 { inside += 1 }
        }
        check(inside >= 294,
              "струя попадает в горшок: \(inside) из 300 (размер \(scale))")
    }
    let origin = Pouring.origin(scale: 1, clearance: Pouring.clearance(over: 0.4))
    check(origin.y - 0.06 > 0.4 - Greenhouse.soil,
          "над высоким растением лейка висит выше листвы")

    // Струйки сеточки: у каждой свой сдвиг и разлёт, и все — в горшок.
    let rose = Pouring.jets(7)
    check(rose.count == 7 && rose[0].hole == .zero && rose[0].width == 1,
          "средняя струйка — в середине и толще")
    check(Set(rose.dropFirst().map { $0.hole }).count == 6,
          "остальные — каждая из своей дырочки")
    check(Pouring.jets(0).isEmpty, "без струек — без воды")
    for scale in [Float(0.35), 1, 2.5] {
        let clearance = Pouring.clearance(over: 0.45)
        let tip = Pouring.tip(scale: scale, clearance: clearance)
        let launch = Pouring.launch(scale: scale)
        let pace = (launch * launch).sum().squareRoot()
        let heading = launch / pace
        let across = SIMD2(-heading.y, heading.x)
        var landed = 0
        for jet in rose {
            let start = tip + across * jet.hole.y * Pouring.rose * scale
            let bent = launch + across * jet.lean.y * pace
            var drop = Droplet(
                position: Vec3(start.x, start.y,
                               jet.hole.x * Pouring.rose * scale),
                velocity: Vec3(bent.x, bent.y, jet.lean.x * pace))
            while drop.position.y > Greenhouse.soil * scale && drop.age < 3 {
                drop.fall(1 / 240)
            }
            let reach = (drop.position.x * drop.position.x
                + drop.position.z * drop.position.z).squareRoot()
            if reach < Greenhouse.potInner * scale * 0.9 { landed += 1 }
        }
        check(landed == rose.count,
              "все струйки сеточки — в горшок (размер \(scale))")
    }
    let low = Pouring.tip(scale: 1, clearance: 0.2, soil: 0.3)
    check(abs(low.y - 0.5) < 1e-5, "у скана земля выше — и лейка выше")

    // Струя целиком: сеточка льёт две секунды, кадры по 1/60.
    for scale in [Float(0.5), 1, 2] {
        let clearance = Pouring.clearance(over: 0.3)
        var rill = Rill(jets: 7)
        let flight = Rill.flight(scale: scale, clearance: clearance)
        rill.begin(scale: scale, flight: flight)
        let tip = Pouring.tip(scale: scale, clearance: clearance)
        let launch = Pouring.launch(scale: scale)
        var first: Double?
        var hits = 0
        var widest = 0
        var broken = false
        var clock = 0.0
        let dt = 1.0 / 60
        while clock < 4 {
            if clock < 2 {
                rill.pour(from: Vec3(tip.x, tip.y, 0),
                          jet: Vec3(launch.x, launch.y, 0),
                          side: Vec3(0, 0, 1), dt: dt)
            } else {
                rill.stop()
            }
            clock += dt
            if let hit = rill.fly(Float(dt),
                                  ground: Greenhouse.soil * scale,
                                  center: .zero,
                                  mouth: Greenhouse.potInner * scale,
                                  floor: -0.02) {
                first = first ?? clock
                hits += 1
                let reach = (hit.x * hit.x + hit.z * hit.z).squareRoot()
                if reach > Greenhouse.potInner * scale { broken = true }
            }
            let mesh = rill.geometry()
            widest = max(widest, mesh.vertices.count)
            if mesh.indices.contains(where: { Int($0) >= mesh.vertices.count })
                || mesh.vertices.contains(where: { $0.position.x.isNaN }) {
                broken = true
            }
            if widest > rill.room.vertices { broken = true }
        }
        check(first.map { $0 < Double(flight) + 0.1 } ?? false,
              "струя долетает до земли за время полёта (размер \(scale))")
        check(hits > 60 && !broken,
              "льётся в горшок, сетка целая и в своих буферах "
                  + "(размер \(scale), точек до \(widest))")
        check(rill.idle, "лейка выпрямилась — струя долетела и кончилась")
    }
}

print("время года:")
do {
    check(Season.side(region: "RU") == .north, "Россия — север")
    check(Season.side(region: "au") == .south, "Австралия — юг")
    check(Season.side(region: "SG") == .tropics, "Сингапур — у экватора")
    check(Season.side(region: nil) == .north, "страна неизвестна — север")
    check(Season.stretch(month: 1, side: .north) > 1.3,
          "январь на севере: срок на треть длиннее")
    check(Season.stretch(month: 7, side: .north) < 0.9,
          "июль на севере: короче")
    check(Season.stretch(month: 7, side: .south)
          == Season.stretch(month: 1, side: .north),
          "южный июль — северный январь")
    check((1 ... 12).allSatisfy { Season.stretch(month: $0, side: .tropics) == 1 },
          "у экватора срок круглый год тот же")
    check(Season.growing(month: 5, side: .north)
          && !Season.growing(month: 12, side: .north)
          && Season.growing(month: 12, side: .south),
          "пора роста: весна и лето своего полушария")
    let steps = (1 ... 12).map { Season.stretch(month: $0, side: .north) }
    check(zip(steps, steps.dropFirst() + [steps[0]]).allSatisfy {
        abs($0 - $1) < 0.25 }, "от месяца к месяцу срок не прыгает")

    var wintry = plant(moisture: 1, dryingDays: 10)
    Season.stretch = 1.35
    check(round2(wintry.period), "13.50", "зимой срок длиннее записанного")
    wintry.dry(days: 13.5)
    check(round2(wintry.moisture), "0.00", "и земля сохнет за зимний срок")
    check(wintry.dryingDays == 10, "записанный срок при этом не меняется")
    Season.stretch = 1
}

print("срок по привычке:")
do {
    var often = plant(moisture: 0.5, dryingDays: 9)
    func entries(_ left: [Double]) -> [Watering] {
        left.enumerated().map {
            Watering(plant: "x", when: Date(timeIntervalSince1970: Double($0.offset)),
                     left: $0.element)
        }
    }
    check(Rhythm.suggest(for: often, log: entries([0.4, 0.3, 0.35])) == 6,
          "поливают при трети воды — срок 9 дней стоит сократить до 6")
    check(Rhythm.suggest(for: often, log: entries([0.4, 0.3])) == nil,
          "двух поливов мало — это ещё не привычка")
    check(Rhythm.suggest(for: often, log: entries([0.05, 0.1, 0.0, 0.15])) == nil,
          "поливают у сухой земли — срок верный")
    check(Rhythm.suggest(for: often,
                         log: entries([0.4, 0.3, 0.35]) + [Watering(
                             plant: "y", when: Date(), left: 0.9)]) == 6,
          "чужие поливы в счёт не идут")
    check(Rhythm.suggest(for: often, log: [
        Watering(plant: "x", when: Date()), Watering(plant: "x", when: Date()),
        Watering(plant: "x", when: Date())]) == nil,
          "журнал прежних сборок без доли воды ничего не предлагает")
    often.quiet = 6
    check(Rhythm.suggest(for: often, log: entries([0.4, 0.3, 0.35])) == nil,
          "отклонённое предложение не повторяется")
    check(Rhythm.suggest(for: often, log: entries([0.6, 0.55, 0.62])) == 4,
          "а новое — предлагается")

    let yard = Garden(first: Seed.state)
    let id = yard.rooms[0].plants[0].id
    let before = yard.plant(id: id)!.moisture
    let pour = yard.water(id, anyway: true)!
    check(round2(yard.log.last?.left ?? -1) == round2(before),
          "полив пишет в журнал, сколько воды оставалось")
    yard.unwater(pour)
    check(!yard.log.contains { $0.plant == id && $0.when == pour.when },
          "отмена находит запись и с долей воды")
    let old = try! JSONDecoder().decode(
        Watering.self, from: Data(#"{"plant":"a","when":0}"#.utf8))
    check(old.left == nil, "запись прежней сборки читается без доли воды")
}

print("подкормка и пересадка:")
do {
    check(Care.usual(for: .cactus).feedEvery == 30
          && Care.usual(for: .violet).feedEvery == 14
          && Care.usual(for: .monstera).repotEvery == 365,
          "сроки ухода — по виду")
    var care = Care(feedEvery: 14, repotEvery: 365)
    care.pass(days: 10, growing: false)
    check(care.sinceFed == 0 && care.sinceRepot == 10,
          "зимой подкормка не считается, а пересадка — да")
    care.pass(days: 14, growing: true)
    check(care.feedDue && !care.repotDue, "за две недели роста — пора подкормить")
    check(Care(feedEvery: nil).feedIn == nil && !Care(feedEvery: nil).feedDue,
          "выключенная подкормка не напоминает")

    let yard = Garden(first: Seed.state)
    let id = yard.rooms[0].plants[0].id
    Season.growing = true
    yard.advance(to: Date().addingTimeInterval(20 * 86_400 / Garden.speed))
    let grown = yard.plant(id: id)!.tending
    check(round2(grown.sinceFed) == "20.00" && round2(grown.sinceRepot) == "20.00",
          "дни ухода идут вместе с влажностью")
    yard.feed(id)
    check(yard.plant(id: id)!.tending.sinceFed == 0
          && yard.plant(id: id)!.tending.sinceRepot > 0,
          "подкормили — счёт подкормки заново")
    yard.advance(to: Date().addingTimeInterval(40 * 86_400 / Garden.speed))
    yard.repot(id)
    check(yard.plant(id: id)!.tending.sinceFed == 0
          && yard.plant(id: id)!.tending.sinceRepot == 0,
          "пересадили — заново оба счёта")
    yard.tend(id, feedEvery: nil, repotEvery: Care.days(months: 18))
    check(yard.plant(id: id)!.tending.feedEvery == nil
          && Care.months(days: yard.plant(id: id)!.tending.repotEvery!) == 18,
          "сроки ухода правятся из настроек")
    let file = try! JSONEncoder().encode(yard.state)
    let back = try! JSONDecoder().decode(GardenState.self, from: file)
    check(back.rooms[0].plants[0].care == yard.plant(id: id)!.care,
          "уход ложится в файл сада")

    // Мелкий уход: опрыскать, повернуть, протереть.
    check(Duty.mist.usual(for: .calathea) == 3
          && Duty.mist.usual(for: .violet) == nil
          && Duty.mist.usual(for: .begonia) == nil,
          "калатею опрыскивают, фиалку и бегонию — нет: опушённые листья гниют")
    check(Duty.turn.usual(for: .orchid) == nil && Duty.turn.usual(for: .ficus) == 14
          && Duty.turn.usual(for: .cactus) == 21,
          "орхидею не вертят, фикус — раз в две недели, кактус — в три")
    check(Duty.wipe.usual(for: .monstera) == 30 && Duty.wipe.usual(for: .violet) == nil,
          "крупные гладкие листья протирают раз в месяц")
    let legacy = try! JSONDecoder().decode(Care.self, from: Data(
        #"{"feedEvery":14,"sinceFed":3,"sinceRepot":0}"#.utf8))
    check(legacy.duties == nil && legacy.feedEvery == 14,
          "уход прежней сборки читается — без мелкого")
    var violet = Plant.new(name: "Фиолетта", species: "Фиалка", dryingDays: 5,
                           id: "v")
    violet.care = legacy
    check(violet.tending.every(.turn) == 14 && violet.tending.every(.mist) == nil,
          "мелкий уход прежнего сада — по виду")
    var mist = Care(duties: [.mist: 3, .turn: 0])
    check(mist.every(.mist) == 3 && mist.every(.turn) == nil
          && mist.every(.wipe) == nil, "ноль и пусто — не напоминать")
    mist.pass(days: 2, growing: false)
    check(round2(mist.left(.mist)!) == "1.00" && !mist.due(.mist),
          "мелкий уход идёт и зимой")
    check(mist.label(.mist) ?? "—", "Опрыскать через 1 день", "подпись со сроком")
    mist.pass(days: 1, growing: true)
    check(mist.due(.mist) && mist.label(.mist) == "Пора опрыскать", "пора опрыскать")
    mist.did(.mist)
    check(mist.since(.mist) == 0 && !mist.due(.mist), "опрыскали — счёт заново")
    check(mist.errands == [.mist], "ждут только включённые дела")
    yard.tend(id, feedEvery: nil, repotEvery: nil,
              duties: [.mist: 5, .wipe: nil])
    let tuned = yard.plant(id: id)!.tending
    check(tuned.every(.mist) == 5 && tuned.every(.wipe) == nil,
          "сроки мелкого ухода — из настроек")
    yard.advance(to: Date().addingTimeInterval(60 * 86_400 / Garden.speed))
    yard.did(.mist, on: id)
    check(yard.plant(id: id)!.tending.since(.mist) == 0, "опрыскали из сада")
}

print("сад в общей папке:")
do {
    let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("sprout-store-\(UUID().uuidString)")
    try! FileManager.default.createDirectory(at: folder,
                                             withIntermediateDirectories: true)
    Store.testing = folder
    defer {
        Store.testing = nil
        try? FileManager.default.removeItem(at: folder)
    }
    let home = Garden(first: Seed.state)
    home.save()
    let other = Garden(first: Seed.state)
    check(other.plantCount == home.plantCount, "второй сад читает тот же файл")
    let id = other.rooms[0].plants[0].id
    other.advance(to: Date().addingTimeInterval(3 * 86_400 / Garden.speed))
    _ = other.water(id, anyway: true)
    check(home.log.count != other.log.count, "пока не перечитал — не знает")
    home.reload()
    check(home.log.count == other.log.count
          && round2(home.plant(id: id)!.moisture) == "1.00",
          "перечитал — видит полив, сделанный мимо него (виджетом)")
    let roster = home.roster
    home.reload()
    check(home.roster == roster, "файл не менялся — перечитывать нечего")

    // Приложение выгрузили на ночь: при запуске сад досчитывает, сколько
    // прошло с записи, а не начинает отсчёт заново.
    let night = 8.0 * 3_600
    var sleeper = Plant.new(name: "Соня", species: "Монстера", dryingDays: 7,
                            id: "sleeper")
    sleeper.moisture = 1
    let asleep = GardenState(owner: "", rooms: [Room(name: "Спальня",
                                                     plants: [sleeper])],
                             savedAt: Date().addingTimeInterval(-night))
    try! JSONEncoder().encode(asleep).write(to: Store.garden!)
    let woke = Garden(first: Seed.state)
    woke.advance()
    let lost = night * Garden.speed / 86_400 / sleeper.period
    check(abs((1 - woke.plant(id: "sleeper")!.moisture) - lost) < 0.001,
          "выгруженное приложение досчитывает ночь: минус "
              + round2(lost))
    let ahead = asleep.rooms(at: Date())[0].plants[0].moisture
    check(abs(ahead - woke.plant(id: "sleeper")!.moisture) < 0.001,
          "виджет видит ту же влажность, что и сад")
    check(asleep.rooms(at: asleep.savedAt.addingTimeInterval(-3_600))[0]
            .plants[0].moisture == 1,
          "в прошлое сад не сохнет")
    woke.save()
    let widget = Garden(first: Seed.state)
    widget.advance()
    _ = widget.water("sleeper", anyway: true)
    woke.reload()
    woke.advance(to: Date().addingTimeInterval(night))
    check(abs((1 - woke.plant(id: "sleeper")!.moisture) - lost) < 0.01,
          "после полива виджетом — отсчёт от его записи")
}

print("погода в файле сада:")
do {
    let warm = Climate(temperature: 30, humidity: 0.3, symbol: "sun.max",
                       taken: Date())
    Climate.settle(warm, on: true)
    check(Climate.current == warm, "поправки взяты из этой погоды")
    let state = GardenState(owner: "", rooms: [], savedAt: Date(),
                            climate: Climate.current)
    let back = try! JSONDecoder().decode(
        GardenState.self, from: JSONEncoder().encode(state))
    check(back.climate == warm, "погода доезжает до виджета через файл")
    Climate.settle(warm, on: false)
    check(Climate.current == nil && Climate.stretch == 1,
          "выключили — погоды в файле нет")
    let old = #"{"owner":"","rooms":[],"savedAt":0}"#
    check((try? JSONDecoder().decode(GardenState.self,
                                     from: Data(old.utf8)))?.climate == nil,
          "в файле прежней сборки погоды нет — и не надо")
}

print("сила телефона:")
do {
    let a14 = Rig.Hardware(gpu: 7, memory: 4, lidar: false)
    let a15 = Rig.Hardware(gpu: 8, memory: 6, lidar: false)
    let a16pro = Rig.Hardware(gpu: 8, memory: 6, lidar: true)
    let a17pro = Rig.Hardware(gpu: 9, memory: 8, lidar: true)
    let a19 = Rig.Hardware(gpu: 9, memory: 8, lidar: false)
    let a19pro = Rig.Hardware(gpu: 9, memory: 12, lidar: true)
    check(Rig.tier(of: a14) == .lite, "A14 — бережно")
    check(Rig.tier(of: a15) == .standard && Rig.tier(of: a16pro) == .standard,
          "A15 и A16 — обычная сила")
    check(Rig.tier(of: a17pro) == .pro && Rig.tier(of: a19) == .pro
          && Rig.tier(of: a19pro) == .pro,
          "A17 Pro и новее — полная сила: iPhone 15 Pro, 16, 17 и Air")
    let full = Rig.of(a19pro)
    let lite = Rig.of(a14)
    check(full.plants > Rig.of(a15).plants && Rig.of(a15).plants > lite.plants,
          "чем сильнее телефон, тем больше растений в саду разом")
    check(full.jets > lite.jets && full.effects && !lite.effects && full.hdr,
          "и больше капель, и дорогие эффекты только на сильных")
    check(Rig.of(a17pro).room && !Rig.of(a19).room,
          "сетка комнаты — только с LiDAR")
    var hot = a19pro
    hot.strained = true
    let cooled = Rig.of(hot)
    check(cooled.tier == .standard && cooled.plants < full.plants,
          "перегрелся — нагрузка ниже")
    check(cooled.detail == full.detail,
          "а детализация моделей та же: иначе горячий телефон пересобирал бы их")

    let stock = Blueprint.stock(.monstera)
    let normal = Botany.grow(stock, species: "Монстера")
    let sharp = Botany.grow(stock, species: "Монстера",
                            detail: Rig.detail(of: a19pro))
    let soft = Botany.grow(stock, species: "Монстера",
                           detail: Rig.detail(of: a14))
    func pixels(_ kit: Kit) -> Int {
        kit.pictures.reduce(0) { $0 + $1.width * $1.height }
    }
    check(sharp.triangles > normal.triangles && normal.triangles > soft.triangles,
          "сетки гуще на сильном телефоне: \(soft.triangles) → "
              + "\(normal.triangles) → \(sharp.triangles)")
    check(pixels(sharp) > pixels(normal) && pixels(normal) > pixels(soft),
          "и рисунки чётче")
    check(sharp.pieces.count == normal.pieces.count
          && abs(sharp.height - normal.height) < 0.001,
          "а само растение то же: те же листья на тех же местах")
    check(Rig.Detail.standard.key != Rig.detail(of: a19pro).key,
          "детализация — часть ключа кэша моделей")
}

print("сад в AR:")
do {
    let spreads: [Float] = [0.2, 0.1, 0.15, 0.3, 0.12, 0.25]
    let heights: [Float] = [0.5, 0.2, 0.3, 0.7, 0.15, 0.4]
    let spots = Plot.layout(spreads: spreads, heights: heights)
    check(spots.count == 6, "у каждого растения своё место")
    var apart = true
    for i in spots.indices {
        for j in spots.indices where j > i {
            let d = spots[i] - spots[j]
            if (d.x * d.x + d.y * d.y).squareRoot() < spreads[i] + spreads[j] {
                apart = false
            }
        }
    }
    check(apart, "листья соседей не залезают друг в друга")
    check(spots[3].y > spots[4].y && spots[0].y > spots[1].y,
          "высокие — дальше низких, не заслоняют")
    let front = spots.indices.filter { spots[$0].y == spots[4].y }
    check(front.count == 4, "в ряду по четыре")
    let middle = front.map { spots[$0].x }.reduce(0, +) / Float(front.count)
    check(abs(middle) < 0.2, "ряд стоит посередине взгляда")
    check(Plot.layout(spreads: [], heights: []).isEmpty, "пустой сад — пусто")
}

print("модель для AR: проценты сборки:")
do {
    // Таблица работы сходится с настоящей сборкой: иначе проценты замирали
    // бы или прыгали к концу. Разошлась — печатаем новую для Effort.swift.
    func grouped(_ value: Int) -> String {
        var digits = String(value)
        var groups: [String] = []
        while digits.count > 3 {
            groups.insert(String(digits.suffix(3)), at: 0)
            digits.removeLast(3)
        }
        return ([digits] + groups).joined(separator: "_")
    }
    var drift = false
    var table: [String] = []
    for preset in Preset.allCases {
        var row: [Int] = []
        for tier in Rig.Tier.allCases {
            let meter = Meter(expected: 1)
            _ = Meter.$current.withValue(meter) {
                Botany.grow(.stock(preset), species: preset.title,
                            detail: .of(tier))
            }
            row.append(meter.done)
            let want = Effort.expected(preset, .of(tier))
            if abs(Double(meter.done - want)) > Double(want) / 100 {
                drift = true
            }
        }
        table.append("        .\(preset.rawValue): ["
            + row.map(grouped).joined(separator: ", ") + "],")
    }
    check(!drift, "таблица работы сходится со сборкой всех видов")
    if drift { print(table.joined(separator: "\n")) }

    var shares: [Double] = []
    let meter = Meter(expected: Effort.expected(.monstera, .standard)) {
        shares.append($0)
    }
    _ = Meter.$current.withValue(meter) {
        Botany.grow(.stock(.monstera), species: "Монстера")
    }
    check(!shares.isEmpty
          && zip(shares, shares.dropFirst()).allSatisfy { $0 < $1 },
          "проценты только растут")
    check(shares.count <= 101,
          "и зовут экран не чаще, чем раз на процент: \(shares.count)")
    check((shares.last ?? 0) > 0.99, "готовая модель доходит до конца")
    check(Meter.current == nil, "вне сборки счётчика нет")
    let heavy = Meter(expected: 1_000)
    _ = Meter.$current.withValue(heavy) {
        Botany.grow(.stock(.fern), species: "Папоротник")
    }
    check(heavy.share == 1,
          "работы больше, чем ждали, — доля упирается в единицу")
}

print("модель для AR: выбор хозяина:")
do {
    let yard = Garden(first: Seed.state)
    let id = yard.rooms[0].plants[0].id
    let colours = Traits(leaf: Channels(90, 160, 60), variegation: nil,
                         flower: nil, pot: nil, density: 1.1, stretch: 1)
    check(yard.plant(id: id)?.plan == nil && yard.plant(id: id)?.scan == nil,
          "в саду по умолчанию — готовые модели видов")
    yard.imagine(id, traits: colours)
    let plan = yard.plant(id: id)?.plan
    check(plan?.traits == colours && plan?.seed == id
            && plan?.preset == Preset.of(yard.plant(id: id)!.species),
          "придумать по снимку — чертёж с чертами снимка и видом растения")
    yard.scanned(id, file: "скан.usdz")
    check(yard.plant(id: id)?.scan == "скан.usdz"
            && yard.plant(id: id)?.plan == nil,
          "скан сменяет модель по снимку: в силе последний выбор")
    yard.imagine(id, traits: colours)
    check(yard.plant(id: id)?.scan == nil, "и наоборот")
    yard.unmodel(id)
    check(yard.plant(id: id)?.plan == nil && yard.plant(id: id)?.scan == nil,
          "вернуть готовую модель вида")
    yard.tune(id, name: "", species: "Комнатное растение",
              dryingDays: yard.plant(id: id)!.dryingDays)
    yard.imagine(id, traits: colours, kind: .fern)
    check(yard.plant(id: id)?.plan?.preset == .fern,
          "вид не узнан по названию — берётся узнанный на снимке")
    check(Preset.known("Комнатное растение") == nil
            && Preset.known("Фикус Бенджамина") == .ficus,
          "по названию узнаётся не всякий вид — и это видно")
    let saved = try? JSONEncoder().encode(Plant.new(name: "Скан",
                                                    species: "Фикус",
                                                    dryingDays: 7))
    check(saved.flatMap { try? JSONDecoder().decode(Plant.self, from: $0) }?
            .scan == nil,
          "растения прежних сборок читаются без скана")
}

print("модель для AR: своя по снимку:")
MainActor.assumeIsolated {
    let bench = Bench()
    let stock = plantNamed("Раз", moisture: 0.5, dryingDays: 7)
    var own = stock
    own.plan = Blueprint(preset: .monstera, traits: Traits(
        leaf: Channels(90, 160, 60), variegation: nil, flower: nil, pot: nil,
        density: 1, stretch: 1), seed: stock.id)
    let stamp = own.plan!.fingerprint
    bench.queue(stock)
    check(bench.share(stock) == nil,
          "без своей модели — ничего не собирается: AR берёт готовую вида")
    check(bench.share(own) == nil, "о ком мастерская не знает — ничего")
    bench.queue(own)
    check(bench.share(own) == 0, "свою модель заказали — сразу ноль")
    bench.note(own.id, stamp: stamp, share: 0.4)
    bench.note(own.id, stamp: stamp, share: 0.3)
    check(bench.share(own) == 0.4, "запоздавший отчёт долю не убавляет")
    check(!bench.built(own), "пока собирается — AR показывает модель вида")
    bench.note(own.id, stamp: stamp, share: 1)
    check(bench.built(own), "собралась — AR покажет её")
    bench.queue(own)
    check(bench.built(own), "повторный заказ собранную не сбрасывает")
    own.plan?.preset = .ficus
    check(bench.share(own) == nil, "сменился вид — прежняя сборка не в счёт")
    check(Bench.percent(0.426), "42%", "проценты — вниз, до целого")
    check(Bench.percent(1.3), "100%", "и не больше сотни")
    check(Bench.preparing(nil), "Модель готовится",
          "пока мастерская не дошла — без процентов")
    check(Bench.preparing(0.5), "Модель готовится: 50%", "дошла — с процентами")
}

print("знакомство и словарик:")
do {
    let terms = Term.allCases
    check(terms.allSatisfy { !$0.title.isEmpty && !$0.meaning.isEmpty
                             && !$0.icon.isEmpty },
          "у каждого слова есть название, пояснение и знак")
    check(Set(terms.map(\.title)).count == terms.count,
          "названия слов не повторяются")
    check(Set(terms.map(\.meaning)).count == terms.count,
          "и пояснения тоже")
    let pages = Tour.pages
    check(pages.count == 3, "в знакомстве три страницы")
    check(pages.contains { $0.id == Tour.reminderPage },
          "страница с временем напоминания есть")
    check(pages.map(\.id) == Array(0 ..< pages.count),
          "страницы идут по порядку с нуля — по ним листает TabView")
    check(pages.allSatisfy { !$0.icon.isEmpty && !$0.title.isEmpty
                             && !$0.text.isEmpty },
          "у каждой страницы есть знак, заголовок и текст")
    // Названия не сверяются: «Замок» и «Пересадка» по-украински те же.
    let russian = terms.map(\.meaning) + pages.flatMap { [$0.title, $0.text] }
    let tongues = ((catalog.strings["Словарик"]?["localizations"]
                    as? [String: Any])?.keys).map { $0.sorted() } ?? []
    check(tongues.count == 47, "словарик переведён на все языки")
    defer { language = "ru" }
    for tongue in tongues {
        language = tongue
        let local = Term.allCases.map(\.meaning)
            + Tour.pages.flatMap { [$0.title, $0.text] }
        // Строки, у которых перевода ещё нет, пока звучат по-русски.
        let same = zip(local, russian).filter { $0 == $1 }.map(\.0)
            .filter { (catalog.strings[$0]?["localizations"]
                       as? [String: Any])?[tongue] != nil }
        check(same.isEmpty,
              "\(tongue): знакомство и словарик переведены \(same)")
    }
    language = "en"
    check(Lang.format("Что значит «%@»", "AR"), "What “AR” means",
          "английский: подпись у «?»")
    check(Term.wave.title, "Wave", "английский: слово из словарика")
}

print("статистика за период:")
do {
    let stretch = Season.stretch
    Season.stretch = 1
    defer { Season.stretch = stretch }
    var week = clock
    week.firstWeekday = 2
    func poured(_ plant: String, _ back: Int, _ hour: Int,
                left: Double?) -> Watering {
        Watering(plant: plant, when: day(back, hour), left: left)
    }
    let yard = [
        Room(name: "Спальня", plants: [
            plantNamed("Баксик", moisture: 0.9, dryingDays: 9),
            plantNamed("Борис", moisture: 0.08, dryingDays: 5),
        ]),
        Room(name: "Кухня", plants: [
            plantNamed("Мурзик", moisture: 0.3, dryingDays: 7),
        ]),
    ]
    let log = [
        poured("Баксик", 0, 9, left: 0.3),
        poured("Борис", 1, 19, left: 0.05),
        poured("Мурзик", 2, 19, left: 0),
        poured("Баксик", 3, 8, left: 0.55),
        poured("Борис", 6, 19, left: 0.25),
        poured("Мурзик", 7, 19, left: 0.3),
        poured("Баксик", 10, 10, left: nil),
        poured("Борис", 40, 10, left: 0.35),
        poured("Борис", 400, 10, left: 0.2),
    ]
    let book = Almanac.of(log, rooms: yard, period: .week, since: day(500),
                          now: noon, calendar: week)
    check(book.total == 5, "за неделю — семь дней с сегодняшним")
    check(book.previous == 2 && book.change == 3,
          "прошлая неделя — два полива, разница плюс три")
    check(book.active == 5 && book.length == 7, "пять дней с поливом из семи")
    check(book.bars.count == 7 && !book.byMonth, "неделя — семь столбиков")
    // Сад сох — по таймеру обновляется живое, без пересчёта истории.
    var drier = yard
    drier[0].plants[0].moisture = 0.2
    let live = book.live(drier)
    check(live.plants.first { $0.name == "Баксик" }?.moisture == 0.2
          && live.bars == book.bars && live.total == book.total,
          "по таймеру живое — влажность — новое, история та же")
    check(live.now == Almanac.now(drier), "«сейчас» — по саду в эту минуту")
    check(book.bars.first!.start < book.bars.last!.start
          && book.bars.last!.count == 1 && book.bars.first!.count == 1,
          "от старого к новому, с сегодняшним в конце")
    check(book.streak == 4 && book.best == 4,
          "череда — четыре дня подряд до сегодня")
    check(book.aim.count(.early) == 1 && book.aim.count(.onTime) == 2
          && book.aim.count(.lastMoment) == 1 && book.aim.count(.dry) == 1,
          "поливы по зонам тени: заранее, вовремя, в последний миг, досуха")
    check(round2(book.aim.share(.onTime)), "0.40", "вовремя — две пятых")
    check(round2(book.aim.typical ?? -1), "0.25",
          "обычно поливают при четверти воды — медиана")
    check(book.aim.usual == .onTime, "чаще всего — вовремя")
    check(book.aim.bins == [2, 0, 1, 1, 0, 1, 0, 0, 0, 0],
          "корзины по десять процентов")
    check(Almanac.Aim.zone(0.4) == .early && Almanac.Aim.zone(0.2) == .onTime
          && Almanac.Aim.zone(0.19) == .lastMoment
          && Almanac.Aim.zone(0.005) == .dry,
          "границы зон — как у тени карточки")
    check(Almanac.Aim([Watering(plant: "x", when: noon)]).known == 0,
          "записи без остатка воды в точность не идут")
    check(book.peakHour == 19 && book.hours[19] == 3,
          "чаще всего поливают в семь вечера")
    check(book.cells.last?.day == week.startOfDay(for: noon)
          && book.cells.last?.count == 1,
          "календарь кончается сегодняшним днём")
    check(week.component(.weekday, from: book.cells.first!.day) == 2,
          "и начинается с начала недели")
    check(book.cells.count > (Almanac.weeks - 1) * 7
          && book.cells.count <= Almanac.weeks * 7,
          "шестнадцать недель, текущая — не целиком")
    check(book.cells.reduce(0) { $0 + $1.count } == 8,
          "в календаре все поливы, кроме прошлогоднего")
    check(book.records.total == 9 && book.records.longest == 4,
          "рекорды — за всё время")
    check(book.records.busiest?.count == 1
          && book.records.busiest?.day == week.startOfDay(for: noon),
          "день с наибольшим числом поливов — последний из равных")
    check(book.records.earliest == 8 * 60 && book.records.latest == 19 * 60,
          "самый ранний полив — в восемь, самый поздний — в семь вечера")
    check(book.weekdays.first?.number == 2,
          "неделя с понедельника, если так в календаре")
    check(book.weekdays.map(\.count) == [0, 1, 1, 1, 1, 1, 0],
          "по дням недели — вторник…суббота")
    check(book.peakDay?.number == 3, "из равных — первый по порядку недели")
    check(book.rooms.map(\.name) == ["Спальня", "Кухня"]
          && book.rooms[0].waterings == 4 && book.rooms[1].waterings == 1,
          "комнаты — по нынешним жильцам")
    check(round2(book.rooms[0].moisture ?? -1), "0.49",
          "средняя влажность комнаты — сейчас")
    check(book.rooms[0].onTime == 0.5 && book.rooms[1].onTime == 0,
          "доля вовремя — по комнате")
    let baksik = book.plants.first { $0.id == "Баксик" }!
    check(baksik.waterings == 2 && baksik.total == 3 && baksik.due == 8
          && baksik.last == day(0, 9),
          "растение: за период, всего, срок и последний полив")
    check(abs((baksik.typical ?? -1) - 0.425) < 1e-9,
          "обычный остаток — по всем поливам с записью")
    check(book.now.calm == 1 && book.now.warn == 1 && book.now.alarm == 1,
          "сейчас: по одному в каждой зоне")
    check(book.now.driest == "Борис" && book.now.levels == [0.08, 0.3, 0.9],
          "самый сухой и полоска от сухого")
    check(book.now.thirsty.map(\.name).first == "Борис"
          && book.now.thirsty.map(\.moisture) == [0.08, 0.3, 0.9]
          && book.now.thirsty[0].status == .urgent,
          "«Самые сухие» — от самого сухого, со статусом движка")
    check(round2(book.now.content), "0.33", "довольна треть")
    check(book.ahead.count == Almanac.horizon, "прогноз на две недели сада")
    check(book.ahead.map(\.count)
            == [1, 0, 1, 0, 0, 1, 0, 0, 1, 1, 1, 0, 0, 0],
          "прогноз: первый полив по карточке, дальше через срок")
    check(book.ahead[8].names == ["Баксик"], "в прогнозе — клички")

    let month = Almanac.of(log, rooms: yard, period: .month, since: day(500),
                           now: noon, calendar: week)
    check(month.total == 7 && month.previous == 1 && month.bars.count == 30,
          "месяц — тридцать дней по дням")
    let year = Almanac.of(log, rooms: yard, period: .year, since: day(500),
                          now: noon, calendar: week)
    check(year.byMonth && year.bars.count == 12 && year.total == 8,
          "год — двенадцать месяцев с текущим")
    check(year.bars.last!.count == 7 && year.bars[10].count == 1,
          "столбик месяца — все поливы месяца")
    let all = Almanac.of(log, rooms: yard, period: .all, since: day(500),
                         now: noon, calendar: week)
    check(all.byMonth && all.total == 9 && all.previous == nil,
          "всё время — по месяцам и без сравнения")
    let young = Almanac.of(Array(log.prefix(3)), rooms: yard, period: .all,
                           since: day(10), now: noon, calendar: week)
    check(!young.byMonth && young.bars.count == 11,
          "молодой сад — по дням, с первого дня")
    let empty = Almanac.of([], rooms: [], period: .week, since: day(3),
                           now: noon, calendar: week)
    check(empty.total == 0 && empty.peakHour == nil && empty.peakDay == nil
          && empty.now.average == nil && empty.tallest == 0,
          "пустой сад — без выдумок")

    let card = PlantBook.of(yard[0].plants[0], log: log, period: .week,
                            since: day(500), now: noon, calendar: week)
    check(card.total == 3 && card.inPeriod == 2 && card.last == day(0, 9),
          "растение в статистике: всего и за период")
    check(card.dues == [8, 17, 26], "три ближайших полива в днях сада")
    check(card.recent.map(\.when) == [day(3, 8), day(0, 9)],
          "поливы периода — от старого к новому")
}

print("планетарий:")
do {
    let stretch = Season.stretch
    Season.stretch = 1
    defer { Season.stretch = stretch }
    let sky = Orrery.orbits([
        plantNamed("Кактус", moisture: 0.5, dryingDays: 57),
        plantNamed("Борис", moisture: 0.5, dryingDays: 5),
        plantNamed("Алоэ", moisture: 0.5, dryingDays: 5),
        plantNamed("Баксик", moisture: 0.5, dryingDays: 9),
    ])
    check(sky.map(\.name) == ["Алоэ", "Борис", "Баксик", "Кактус"],
          "орбиты от быстрых к терпеливым, равные — по кличке")
    check(sky.first!.radius == Orrery.inner && sky.last!.radius == Orrery.outer,
          "ближняя и дальняя — по краям")
    check(sky.map(\.rank) == [0, 1, 2, 3], "номера по порядку")
    check(Orrery.angle(moisture: 1) == 0, "политая — на луче")
    check(abs(Orrery.angle(moisture: 0) - 2 * .pi) < 1e-9,
          "сухая — снова на луче, круг спустя")
    check(abs(Orrery.angle(moisture: 0.5) - .pi) < 1e-9,
          "половина воды — внизу")
    check(abs((Orrery.angle(moisture: 0.9) - Orrery.angle(moisture: 1))
              - (Orrery.angle(moisture: 0) - Orrery.angle(moisture: 0.1)))
              < 1e-9,
          "ход ровный: у луча не быстрее, чем внизу")
    let half = Orrery.Orbit(id: "x", name: "x", period: 10, moisture: 0.5,
                            radius: 0.5, rank: 0)
    let coming = Orrery.sky([half], ahead: 4.999)[0].angle
    let gone = Orrery.sky([half], ahead: 5.001)[0].angle
    check(2 * .pi - coming < 0.01 && gone < 0.01,
          "луч планета проходит в миг полива, не перескакивая")
    check(Spheres.notes(Orrery.crossings([half], within: 30), count: 1)
            .map { round2($0.at) } == ["3.33", "10.00", "16.67"],
          "нота — когда планета на луче")
    check(round2(Orrery.moisture(half, after: 3)), "0.20",
          "до сухой земли — сохнет по сроку")
    check(round2(Orrery.moisture(half, after: 5)), "1.00",
          "высохла — полили, снова полная")
    check(round2(Orrery.moisture(half, after: 7)), "0.80", "и сохнет заново")
    check(Orrery.crossings([half], within: 30).map(\.day) == [5, 15, 25],
          "поливы — когда высохнет, потом через срок")
    var dry = half
    dry.moisture = 0
    dry.period = 7
    check(Orrery.crossings([dry], within: 30).map(\.day) == [0, 7, 14, 21, 28],
          "сухую ждут уже сейчас")
    let crowd = Orrery.orbits([
        plantNamed("Раз", moisture: 0.4, dryingDays: 5),
        plantNamed("Два", moisture: 0.2, dryingDays: 10),
        plantNamed("Три", moisture: 0.1, dryingDays: 20),
        plantNamed("Четыре", moisture: 0.9, dryingDays: 30),
    ])
    let parades = Orrery.parades(crowd, within: 30)
    check(parades.first?.day == 2 && parades.first?.ids.count == 3,
          "парад — трое в один день")
    check(Set(parades.first?.names ?? []) == ["Раз", "Два", "Три"],
          "с кличками")
    check(Orrery.parades(crowd, within: 30, least: 5).isEmpty,
          "пятерых в один день не бывает")
    check(Orrery.omens(crowd) == [
        .zenith(name: "Три", waiting: false),
        .swift(name: "Раз", period: 5),
        .patient(name: "Четыре", period: 30),
        .conjunction(names: ["Раз", "Два", "Три"], day: 2),
        .opposition("Раз", "Четыре"),
    ], "приметы: у луча, Меркурий, Нептун, соединение и противостояние")
    check(Orrery.omens([dry]) == [.zenith(name: "x", waiting: true)],
          "одинокой планете сходиться не с кем; сухая ждёт у луча")
    check(Orrery.omens([]).isEmpty, "пустое небо — без примет")
    check(Spheres.lead > 0 && Spheres.lead < 0.3,
          "картинка впереди звука — на путь кадра, не больше")
}

print("музыка сфер:")
do {
    let top = Spheres.pitch(rank: 0, of: 5)
    let low = Spheres.pitch(rank: 4, of: 5)
    check(round2(low), "220.00", "дальняя орбита — ля малой октавы")
    check(top > 900 && top < 1_000, "ближняя — на две с лишним октавы выше")
    check((0 ..< 5).map { Spheres.pitch(rank: $0, of: 5) }
            == (0 ..< 5).map { Spheres.pitch(rank: $0, of: 5) }
                .sorted(by: >),
          "чем ближе орбита, тем выше")
    let notes = Spheres.notes([Orrery.Crossing(id: "x", day: 15, rank: 0)],
                              count: 1)
    check(round2(notes.first?.at ?? -1), "10.00",
          "середина месяца — на десятой секунде")
    let sound = Spheres.render([Spheres.Note(at: 1, pitch: 440)])
    let second = Spheres.rate * Spheres.channels
    let length = Int((Spheres.seconds + Spheres.tail) * Double(Spheres.rate))
        * Spheres.channels
    check(sound.count == length, "длина — месяц и хвост, оба канала")
    check(sound.prefix(second).allSatisfy { $0 == 0 },
          "до первой ноты тишина")
    let ring = sound[second ..< second + second / 10]
    check(ring.contains { abs($0) > 0.3 }, "нота звучит")
    check(sound.allSatisfy { abs($0) <= 0.91 }, "громкость с запасом")
    check(abs(sound.last ?? 1) < 0.001, "к концу — стихает, без щелчка")
    let crowd = (0 ..< 12).map {
        Spheres.Note(at: 2, pitch: Spheres.pitch(rank: $0, of: 12))
    }
    check(Spheres.render(crowd).allSatisfy { abs($0) <= 0.91 },
          "плотный парад не зашкаливает")
    let wide = Spheres.render([Spheres.Note(at: 1, pitch: 440, pan: -1)])
    let heard = wide[second ..< second + second / 10]
    let left = stride(from: heard.startIndex, to: heard.endIndex, by: 2)
        .map { abs(heard[$0]) }.max() ?? 0
    let right = stride(from: heard.startIndex + 1, to: heard.endIndex, by: 2)
        .map { abs(heard[$0]) }.max() ?? 0
    check(left > 0.3 && right < left / 4, "нота слева — в левом канале")
    let file = Spheres.wav(sound)
    check(file.count == 44 + 2 * sound.count, "WAV: заголовок и 16 бит")
    check(String(decoding: file.prefix(4), as: UTF8.self) == "RIFF"
          && String(decoding: file[8 ..< 12], as: UTF8.self) == "WAVE",
          "WAV: метки на месте")
    check(file[22] == UInt8(Spheres.channels) && file[23] == 0,
          "WAV: стерео")
}

print("подсказки экранов:")
do {
    let all = Walk.allCases.flatMap(\.hints)
    check(Walk.allCases.allSatisfy { !$0.hints.isEmpty },
          "у каждого экрана есть подсказки")
    check(all.allSatisfy { !$0.title.isEmpty && !$0.text.isEmpty },
          "у каждой — заголовок и текст")
    check(all.count == Hint.Target.allCases.count
          && Set(all.map(\.target)).count == all.count,
          "каждое место подсвечивается ровно одной подсказкой")
    check(all.allSatisfy { $0.target.rawValue.contains(".") },
          "имя места — «экран.место»")
    let russian = all.map(\.text)
    let tongues = ((catalog.strings["Словарик"]?["localizations"]
                    as? [String: Any])?.keys).map { $0.sorted() } ?? []
    defer { language = "ru" }
    for tongue in tongues {
        language = tongue
        let local = Walk.allCases.flatMap(\.hints).map(\.text)
        // Переводы на паузе: подсказки, которых в каталоге этого языка ещё
        // нет, показываются по-русски — их не считаем. Переведённые должны
        // быть переведены.
        let same = zip(local, russian).filter { pair in
            let known = (catalog.strings[pair.1]?["localizations"]
                         as? [String: Any])?[tongue] != nil
            return known && pair.0 == pair.1
        }.map(\.0)
        check(same.isEmpty, "\(tongue): подсказки переведены \(same)")
    }
}

print("уезжаю:")
do {
    let rooms = [Room(name: "Кухня", plants: [
        plantNamed("папоротник", moisture: 0.2, dryingDays: 5),
        plantNamed("кактус", moisture: 0.9, dryingDays: 30),
        plantNamed("фикус", moisture: 0.5, dryingDays: 8),
    ])]
    let needs = Trip.needs(in: rooms, days: 12)
    check(needs.map(\.plant.id) == ["папоротник", "фикус"],
          "соседу — те, кто не дождётся, от самого быстрого")
    check(needs[0].visits == [4, 8], "папоротник: полить на 4-й и 8-й день")
    check(needs[1].visits == [7], "фикус: на 7-й")
    check(needs.allSatisfy { need in
        let stops = [0] + need.visits + [12]
        return zip(stops, stops.dropFirst()).allSatisfy {
            Double($1 - $0) <= need.dries }
    }, "ни одно растение не остаётся без воды дольше своего срока")
    check(Trip.fine(in: rooms, days: 12).map(\.id) == ["кактус"],
          "кактус дождётся сам")
    check(Trip.needs(in: rooms, days: 3).isEmpty, "на три дня — никого")
    let leave = Date(timeIntervalSince1970: 1_750_000_000)
    let back = Calendar.current.date(byAdding: .day, value: 12, to: leave)!
    check(Trip.days(from: leave, to: back) == 12, "дни поездки — по календарю")
    let memo = Trip.memo(needs, leave: leave, back: back)
    check(memo.contains("папоротник") && memo.contains("фикус")
          && !memo.contains("кактус"),
          "в памятке — только те, кого надо полить")
    check(Trip.memo([], leave: leave, back: back).contains("поливать никого"),
          "никого — так и написано")

    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC")!
    func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        utc.date(from: DateComponents(year: 2026, month: 9, day: day,
                                      hour: hour, minute: minute))!
    }
    check(Trip.departure(after: at(25, 14, 37), calendar: utc) == at(26, 15),
          "уезжают по умолчанию завтра, в начале следующего часа")
    check(Trip.countdownStart(to: at(25, 21), now: at(25, 14)) == at(25, 14),
          "за семь часов до отъезда отсчёт начинается сразу")
    check(Trip.countdownStart(to: at(26, 9), now: at(25, 14)) == at(26, 1),
          "за девятнадцать — за восемь часов до отъезда: раньше погас бы")
    check(Trip.countdownStart(to: at(25, 13), now: at(25, 14)) == nil,
          "уехавшему отсчитывать нечего")
    let now = at(25, 20)
    let fresh = rooms.flatMap(\.plants).map {
        Watering(plant: $0.id, when: at(25, 9))
    }
    check(Trip.watered(rooms, log: fresh, now: now),
          "все политы утром — к вечернему отъезду готовы")
    check(!Trip.watered(rooms, log: Array(fresh.dropFirst()), now: now),
          "сухой папоротник не полили — не готовы")
    check(Trip.watered(rooms, log: [fresh[0]], now: now),
          "влажный кактус и фикус в норме перед отъездом не льют — готовы")
    check(!Trip.watered(rooms, log: fresh, now: at(26, 10)),
          "полив суточной давности — уже не перед отъездом")
    check(Trip.firstVisit(needs, leave: at(25, 20), calendar: utc) == at(29, 0),
          "сосед придёт впервые на четвёртый день, в полночь дня")
    check(Trip.firstVisit([], leave: at(25, 20), calendar: utc) == nil,
          "соседу никого — и приходить незачем")
}

print("обход сада:")
do {
    let rooms = [
        Room(name: "Кухня", plants: [
            plantNamed("папоротник", moisture: 0.15, dryingDays: 5),
            plantNamed("кактус", moisture: 0.9, dryingDays: 30),
        ]),
        Room(name: "Спальня", plants: [
            plantNamed("фикус", moisture: 0.18, dryingDays: 8),
            plantNamed("фиалка", moisture: 0.05, dryingDays: 4),
        ]),
    ]
    let stops = Round.stops(in: rooms) { "\($0.id).jpg" }
    check(stops.map(\.id) == ["фиалка", "папоротник", "фикус"],
          "в обходе — кого полить сегодня, от самого сухого")
    check(stops.map(\.room) == ["Спальня", "Кухня", "Спальня"],
          "у каждого — своя комната")
    check(stops[0].percent == 5 && stops[0].thumb == "фиалка.jpg",
          "проценты и картинка — с начала обхода")
    let many = [Room(name: "Зал", plants: (0 ..< 20).map {
        plantNamed("растение \($0)", moisture: 0.01 * Double($0),
                   dryingDays: 5)
    })]
    check(Round.stops(in: many).count == Round.limit,
          "больше дюжины в обход не берём")
    let long = String(repeating: "о", count: 50)
    check(Round.clip(long).count == Round.nameLimit
          && Round.clip(long).hasSuffix("…"),
          "длинное имя режется многоточием")
    check(Round.clip("Баксик") == "Баксик", "короткое — как есть")

    let start = Date(timeIntervalSince1970: 1_790_000_000)
    let alive = Set(rooms.flatMap(\.plants).map(\.id))
    var log = [Watering(plant: "фиалка", when: start.addingTimeInterval(-60))]
    var marked = Round.mark(stops, log: log, since: start, alive: alive)
    check(Round.passed(marked) == 0,
          "полив до начала обхода — не полив обхода")
    log.append(Watering(plant: "фиалка", when: start.addingTimeInterval(60)))
    marked = Round.mark(marked, log: log, since: start, alive: alive)
    check(marked[0].mark == .watered && Round.next(marked)?.id == "папоротник",
          "полили первого — следующий на очереди")
    marked = Round.skip("папоротник", in: marked)
    check(marked[1].mark == .skipped && Round.next(marked)?.id == "фикус",
          "пропустили — дальше, не поливая")
    check(Round.passed(marked) == 2 && Round.watered(marked) == 1,
          "пройдено двое, полит один")
    log.append(Watering(plant: "папоротник", when: start.addingTimeInterval(90)))
    marked = Round.mark(marked, log: log, since: start, alive: alive)
    check(marked[1].mark == .watered,
          "пропущенного полили с экрана растения — полит")
    marked = Round.mark(marked, log: Array(log.dropLast()), since: start,
                        alive: alive)
    check(marked[1].mark == .waiting, "полив отменили — снова ждёт")
    marked = Round.mark(marked, log: log, since: start,
                        alive: alive.subtracting(["фикус"]))
    check(marked[2].mark == .skipped && Round.next(marked) == nil,
          "растение убрали из сада — пропущено, обход пройден")

    func crowd(_ letter: String) -> [Round.Stop] {
        Round.stops(in: [Room(
            name: String(repeating: letter, count: 40),
            plants: (0 ..< 12).map { _ in
                Plant(id: UUID().uuidString,
                      name: String(repeating: letter, count: 40),
                      species: "x", moisture: 0.1, dryingDays: 5,
                      addedOn: DateComponents(year: 2024, month: 1, day: 1))
            })]) { _ in String(repeating: "f", count: 16) + ".jpg" }
    }
    let plain = crowd("я")
    check(plain.count == Round.limit && Round.weight(plain) <= Round.budget,
          "дюжина длинных русских имён влезает: \(Round.weight(plain)) байт")
    let heavy = crowd("🌵")
    check(!heavy.isEmpty && heavy.count < Round.limit
          && Round.weight(heavy) <= Round.budget,
          "имена из эмодзи тяжелее — остановок меньше, но в пределах: "
          + "\(heavy.count), \(Round.weight(heavy)) байт")
    let back = try? JSONDecoder().decode([Round.Stop].self,
                                         from: JSONEncoder().encode(marked))
    check(back == marked, "остановки обхода переживают упаковку")
}

print("сад на часах:")
do {
    check(Thirst.warnBelow == MoistureStatus.soonBelow
          && Thirst.alarmBelow == MoistureStatus.urgentBelow,
          "тень на карточке — от порогов статуса")
    check(Wrist.group == Store.group, "часы ищут ту же группу, что телефон")
    let rooms = [
        Room(name: "Кухня", plants: [
            plantNamed("папоротник", moisture: 0.15, dryingDays: 5),
            plantNamed("кактус", moisture: 0.9, dryingDays: 30),
        ]),
        Room(name: "Спальня", plants: [
            plantNamed("фикус", moisture: 0.35, dryingDays: 8),
        ]),
    ]
    let start = Date(timeIntervalSince1970: 1_790_000_000)
    var wrist = Wrist.of(rooms, at: start)
    check(wrist.pots.map(\.id) == ["папоротник", "фикус", "кактус"],
          "на часах — от самого сухого")
    check(wrist.pots[1].room == "Спальня", "у каждого своя комната")
    check(wrist.thirsty.map(\.id) == ["папоротник"]
          && wrist.thirsty.map(\.id)
              == MoistureStatus.needsWater(in: rooms).map(\.id),
          "просит воды тот же, кого полить сегодня на телефоне")
    check(wrist.pots[1].status == .soon && wrist.pots[0].status == .urgent,
          "статус на часах — тем же движком")
    let plants = rooms.flatMap(\.plants)
    check(wrist.pots.allSatisfy { pot in
        let plant = plants.first { $0.id == pot.id }!
        return pot.days == plant.daysUntilWatering
            && pot.label == plant.wateringLabel
    }, "срок и подпись — как на карточке в приложении")
    wrist.water("папоротник", at: start.addingTimeInterval(60), anyway: true)
    check(wrist.pots.last?.id == "папоротник" && wrist.pots.last?.moisture == 1,
          "полили с часов — полон и ушёл в конец")
    check(wrist.thirsty.isEmpty, "полили — просить некому")
    let before = Wrist.of(rooms, at: start.addingTimeInterval(30))
    check(before.older(than: wrist),
          "посылка телефона, собранная до полива, его не перетрёт")
    let after = Wrist.of(rooms, at: start.addingTimeInterval(90))
    check(!after.older(than: wrist), "а собранная после — примется")
    let back = wrist.encoded().flatMap(Wrist.decoded)
    check(back == wrist, "сад на часах переживает упаковку")

    var sleeping = rooms
    let tomorrow = start.addingTimeInterval(86_400)
    sleeping[0].plants[0].snoozed = tomorrow
    let postponed = Wrist.of(sleeping, at: start)
    check(postponed.thirsty.isEmpty, "на часах отсрочка тоже убирает растение из очереди")
    check(postponed.projected(at: tomorrow).thirsty.contains { $0.id == "папоротник" },
          "циферблат снимает отсрочку и без телефона")

    var sensor = Wrist(pots: [
        Wrist.Pot(id: "a", name: "а", room: "", moisture: 0.3, period: 5, measured: true),
        Wrist.Pot(id: "b", name: "б", room: "", moisture: 0.4, period: 4),
    ], sent: start)
    let dry = sensor.projected(at: tomorrow)
    check(dry.pots.first?.id == "b" && dry.thirsty.map(\.id) == ["b"],
          "отсчёт на часах меняет порядок и число ждущих воды")
    check(dry.pots.last?.moisture == 0.3, "циферблат не высушивает показание датчика")
    check(sensor.water("a", at: tomorrow) && sensor.pots.last?.estimated == true,
          "ручной полив на часах возвращает расчётную влажность")
    check(sensor.pots.first?.moisture == dry.pots.first?.moisture,
          "полив одного растения не останавливает отсчёт остальных")
    check(!sensor.water("a", at: tomorrow), "повторный полив требует подтверждения")

    let request = Wrist.Request(id: "1", plant: "папоротник",
                                when: start.addingTimeInterval(60), anyway: false)
    wrist.pending = [request]
    check(wrist.encoded().flatMap(Wrist.decoded)?.pending == [request],
          "очередь поливов переживает перезапуск часов")
    wrist.receive(after)
    check(wrist.pending == [request] && wrist.pots.last?.id == "папоротник",
          "несвязанный слепок телефона не откатывает полив без подтверждения")
    wrist.receive(before, acknowledging: request.id)
    check(wrist.pending == nil && wrist.sent == after.sent,
          "запоздавшее подтверждение убирает полив из очереди, сохраняя новый сад")
}

print("визуальный интеллект:")
do {
    func seen(_ pairs: [(String, Double)]) -> [Sighting] {
        pairs.map { Sighting(name: $0.0, confidence: $0.1) }
    }
    check(Likeness.sight(seen([("Monstera deliciosa", 0.3), ("plant", 0.9)]))
          == Likeness.Sight(preset: .monstera),
          "монстера в кадре — вид узнан, хоть «растение» и увереннее")
    check(Likeness.sight(seen([("houseplant", 0.8)]))
          == Likeness.Sight(preset: nil),
          "просто растение — вид не узнан, но это растение")
    check(Likeness.sight(seen([("dog", 0.9), ("animal", 0.8)])) == nil,
          "собака — не растение, Баксиком её не назовём")
    check(Likeness.sight(seen([("cactus", 0.01)])) == nil,
          "слабый ярлык не в счёт")
    check(Likeness.sight(seen([("Rosemary", 1)]))
          == Likeness.Sight(preset: .rosemary),
          "розмарин не спутан с розой")

    let own = Likeness.Candidate(id: "Баксик", distance: 0.4, kin: true,
                                 own: true)
    let twin = Likeness.Candidate(id: "Близнец", distance: 0.7, kin: true,
                                  own: true)
    let shop = Likeness.Candidate(id: "Магазинная", distance: 0.5, kin: true,
                                  own: false)
    let cactus = Likeness.Candidate(id: "Кеша", distance: 1.3, kin: false,
                                    own: true)
    let blind = Likeness.Candidate(id: "Без фото", distance: nil, kin: true,
                                   own: false)
    check(Likeness.rank([cactus, twin, own, shop, blind])
          == ["Баксик", "Магазинная", "Близнец"],
          "ближе всех — свой снимок; не больше трёх; непохожий не показан")
    let plain = Likeness.Candidate(id: "Фикус", distance: 0.6, kin: false,
                                   own: true)
    let kin = Likeness.Candidate(id: "Монстера", distance: 0.7, kin: true,
                                 own: true)
    check(Likeness.rank([plain, kin]) == ["Монстера", "Фикус"],
          "совпавший вид подтягивает ближе")
    check(Likeness.rank([cactus]).isEmpty, "далёкое сходство — не ответ")
}

print("кошкам и собакам:")
do {
    func harm(_ species: String) -> String {
        Toxicity.of(species).map { "\($0)" } ?? "—"
    }
    check(harm("Монстера"), "toxic", "монстера ядовита")
    check(harm("Фаленопсис"), "safe", "орхидея безопасна")
    check(harm("Лилия"), "lily", "лилия — смертельно для кошек")
    check(harm("Спатифиллум (лилия мира)"), "toxic",
          "спатифиллум — не лилия, хоть и зовётся")
    check(harm("Calla lily"), "toxic", "калла — не лилия")
    check(harm("Бамбук"), "toxic", "бамбук в горшке — драцена")
    check(harm("Нолина"), "safe", "нолина безопасна, хоть модель — юкка")
    check(harm("Саговая пальма"), "deadly", "саговник смертелен, хоть и пальма")
    check(harm("Пальма хамедорея"), "safe", "хамедорея безопасна")
    check(harm("Роза пустыни"), "toxic", "адениум — не роза")
    check(harm("Роза"), "safe", "роза безопасна")
    check(harm("Восковой плющ"), "safe", "хойя — не плющ")
    check(harm("Плющ"), "toxic", "плющ ядовит")
    check(harm("Альпийская фиалка"), "toxic", "цикламен — не фиалка")
    check(harm("Фиалка"), "safe", "фиалка безопасна")
    check(harm("Гербера"), "safe", "гербера безопасна, хоть модель — хризантема")
    check(harm("Цветущий кактус"), "safe", "общее слово не прячет вид")
    check(harm("Кустик мяты"), "toxic", "мята ядовита")
    check(harm("Зелень"), "—", "зелень — неизвестно, молчим")
    check(harm("Цветок"), "—", "цветок — неизвестно")
    check(harm("Суккулент"), "—", "суккулент бывает всякий")
    check(harm("Пряные травы"), "—", "травы — всякие")
    check(harm("Кошачья трава"), "safe", "кошачья трава — для кошек")
    check(harm("Базилик"), "safe", "базилик безопасен")
    check(harm("Snake plant"), "toxic", "сансевиерия по-английски")
    check(harm("Кракозябра"), "—", "незнакомое — молчим")
    check(Preset.allCases.filter { $0.toxicity == nil } == [.herbs],
          "у каждой модели, кроме трав, ответ есть")
    check(Toxicity.lily.line == "Смертельно опасно для кошек",
          "строка про лилию")
}

print("узор по времени года:")
do {
    func motif(_ month: Int, _ day: Int, _ side: Season.Side) -> String {
        "\(Season.motif(month: month, day: day, side: side))"
    }
    check(motif(12, 20, .north), "garland", "гирлянда — с 20 декабря")
    check(motif(1, 10, .north), "garland", "и по 10 января")
    check(motif(12, 19, .north), "snow", "до неё — снежинки")
    check(motif(1, 11, .north), "snow", "после неё — снова снежинки")
    check(motif(2, 28, .north), "snow", "февраль — снежинки")
    check(motif(3, 1, .north), "plain", "весной узор обычный")
    check(motif(7, 15, .north), "plain", "летом тоже")
    check(motif(9, 1, .north), "leaves", "сентябрь — кленовые листья")
    check(motif(11, 30, .north), "leaves", "ноябрь — листья")
    check(motif(7, 1, .south), "snow", "на юге июль — зима")
    check(motif(4, 15, .south), "leaves", "а апрель — осень")
    check(motif(12, 31, .south), "garland", "Новый год на юге — тоже гирлянда")
    check(motif(1, 20, .south), "plain", "январь на юге — лето")
    check(motif(1, 20, .tropics), "plain", "у экватора ни снега")
    check(motif(10, 20, .tropics), "plain", "ни листопада")
    check(motif(12, 25, .tropics), "garland", "а гирлянда есть")
    check("\(Motif.snow.dress([0, 1]))", "[0, 1, 4]",
          "зимой к выбранному добавляется снежинка")
    check("\(Motif.leaves.dress([3, 2]))", "[2, 3, 5]",
          "осенью — клён, набор по порядку")
    check("\(Motif.garland.dress([0]))", "[0, 1]",
          "гирлянде нужны капли — добавляются")
    check("\(Motif.garland.dress([0, 1]))", "[0, 1]",
          "капли уже есть — набор тот же")
    check("\(Motif.plain.dress([2]))", "[2]", "без времени года — как выбрано")
    let festive = Festive()
    var winter = DateComponents()
    winter.year = 2026
    winter.month = 2
    winter.day = 3
    winter.hour = 12
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    let february = calendar.date(from: winter)!
    let first = festive.settle(on: true, now: february, region: "RU",
                               calendar: calendar)
    check(first.map { "\($0)" } ?? "—", "plain",
          "первая установка отвечает прежним узором")
    check("\(festive.motif)", "snow", "в феврале в России — снежинки")
    check(festive.settle(on: true, now: february, region: "RU",
                         calendar: calendar) == nil,
          "тот же день — ничего не меняется")
    check("\(festive.settle(on: true, now: february, region: "AU", calendar: calendar).map { "\($0)" } ?? "—")",
          "snow", "в Австралии февраль — лето: прежние снежинки уходят")
    check("\(festive.motif)", "plain", "и узор обычный")
    festive.settle(on: false, now: february, region: "RU", calendar: calendar)
    check("\(festive.motif)", "plain", "выключено — узор обычный круглый год")
}

print("сроки в календаре:")
do {
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC")!
    let noon = utc.date(from: DateComponents(year: 2026, month: 5, day: 10,
                                             hour: 12))!
    func day(_ number: Int) -> Date {
        utc.date(from: DateComponents(year: 2026, month: 5, day: number))!
    }
    let stretch = Season.stretch, growing = Season.growing
    Season.stretch = 1
    Season.growing = true
    // Срок — двое суток: время сада настоящее.
    var baksik = Plant.new(name: "Баксик", species: "Монстера",
                           dryingDays: 2, id: "b", on: noon, calendar: utc)
    baksik.moisture = 0.5
    baksik.care = Care()
    var lera = Plant.new(name: "Лера", species: "Фикус", dryingDays: 2,
                         id: "l", on: noon, calendar: utc)
    lera.moisture = 0.5
    lera.care = Care(feedEvery: 30, sinceFed: 29)
    // Полсуток — два полива в сутки.
    var prickly = Plant.new(name: "Колючка", species: "Кактус",
                            dryingDays: 0.5, id: "k", on: noon, calendar: utc)
    prickly.moisture = 0
    var still = Plant.new(name: "Камень", species: "Литопс", dryingDays: 0,
                          id: "s", on: noon, calendar: utc)
    still.moisture = 0.5
    let rooms = [Room(name: "Гостиная", plants: [baksik, lera]),
                 Room(name: "Кухня", plants: [prickly, still])]
    let plan = Agenda.plan(rooms, now: noon, horizon: 7, calendar: utc)
    let water = plan.filter { $0.chore == .water }
    let feed = plan.filter { $0.chore == .feed }
    check("\(water.count)", "7", "полив — событие на каждый день недели")
    check("\(feed.count)", "1", "подкормка — одна, через сутки")
    check(water.first?.day == day(10), "сухая колючка — сегодня")
    check(water.first?.pots.map(\.name) == ["Колючка"],
          "а больше сегодня никого")
    let second = water.first { $0.day == day(11) }
    check(second?.title ?? "—", "Полить: Баксик, Лера, Колючка",
          "половина из двух суток — завтра, в порядке сада")
    check(second?.notes ?? "—", "Гостиная: Баксик, Лера\nКухня: Колючка",
          "в заметке — по строке на комнату")
    check(feed.first?.title ?? "—", "Подкормить: Лера",
          "подкормка в тот же день отдельным событием")
    check(water.allSatisfy { entry in
        Set(entry.pots.map(\.id)).count == entry.pots.count
    }, "два полива за сутки — одна строка")
    check(water.filter { $0.pots.contains { $0.name == "Баксик" } }
        .map(\.day) == [day(11), day(13), day(15)],
          "дальше — через двое суток, пока не кончится неделя")
    check(!plan.contains { $0.pots.contains { $0.name == "Камень" } },
          "без срока в календаре не бывает")
    Season.growing = false
    check(!Agenda.plan(rooms, now: noon, horizon: 7, calendar: utc)
        .contains { $0.chore == .feed }, "зимой подкормки в календаре нет")
    var misty = baksik
    misty.care = Care(duties: [.mist: 1, .turn: 0, .wipe: 0],
                      dutiesSince: [.mist: 0.75])
    let dew = Agenda.plan([Room(name: "Спальня", plants: [misty])], now: noon,
                          horizon: 7, calendar: utc)
        .filter { $0.chore == .mist }
    check(dew.map(\.day) == (10 ... 16).map { day($0) },
          "опрыскивание — в Календаре: раз в сутки")
    check(dew.first?.title ?? "—", "Опрыскать: Баксик", "событие опрыскивания")
    Season.stretch = stretch
    Season.growing = growing
}

print("награды:")
do {
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC")!
    func at(_ day: Int, _ hour: Int, month: Int = 3, year: Int = 2026) -> Date {
        utc.date(from: DateComponents(year: year, month: month, day: day,
                                      hour: hour))!
    }
    let stretch = Season.stretch
    Season.stretch = 1
    let since = at(1, 0)
    check(Award.allCases.allSatisfy { award in
        !award.steps.isEmpty && zip(award.steps, award.steps.dropFirst())
            .allSatisfy { $0 < $1 }
    }, "ступени каждой награды растут")
    check(Award.allCases.allSatisfy { award in
        (1 ... award.levels).allSatisfy {
            !award.title($0).isEmpty && !award.detail($0).isEmpty
        }
    }, "у каждой ступени есть название и за что")
    check(Set(Award.allCases.flatMap { award in
        (1 ... award.levels).map { award.title($0) }
    }).count == Award.total, "названия ступеней не повторяются")
    check(Award.botanist.steps.last! <= Preset.allCases.count,
          "верхний ботаник достижим — видов хватает")
    check(Rank(.drops, 3).alloy == .gold && Rank(.drops, 5).alloy == .jade
          && Rank(.feeder, 9).level == 3,
          "металл — по уровню, уровень — не выше лестницы")
    // Неделя подряд, каждый день в полдень, вовремя — 30% воды.
    var log = (1 ... 7).map { Watering(plant: "a", when: at($0, 12), left: 0.3) }
    var trophies = Trophies.of(log, rooms: [], since: since, now: at(8, 12),
                               calendar: utc)
    check(trophies.reached[.drops] == [at(1, 12)],
          "первая капля — с первым поливом, до десяти далеко")
    check(trophies.reached[.streak] == [at(3, 12), at(7, 12)],
          "три дня подряд — на третий, неделя — на седьмой")
    check("\(trophies.count(.drops))", "7", "набрано семь поливов")
    check("\(trophies.count(.bullseye))", "7", "семь поливов вовремя подряд")
    check(trophies.level(.earlyBird) == 0, "в полдень — не жаворонок")
    // Пропуск дня рвёт череду, поздний полив — серию вовремя.
    log.append(Watering(plant: "a", when: at(9, 12), left: 0.1))
    log += (10 ... 19).map { Watering(plant: "a", when: at($0, 12), left: 0.25) }
    trophies = Trophies.of(log, rooms: [], since: since, now: at(20, 12),
                           calendar: utc)
    check(trophies.reached[.drops]?.last == at(11, 12),
          "десятый полив — одиннадцатого")
    check(trophies.reached[.bullseye] == [at(19, 12)],
          "десять вовремя подряд — считая после позднего полива")
    check(trophies.level(.streak) == 2, "месяца подряд ещё нет")
    check("\(trophies.count(.streak))", "11",
          "самая длинная череда — после пропуска, одиннадцать дней")
    // Особые дни — разные дни, а не поливы.
    let dawn = [Watering(plant: "a", when: at(3, 5), left: 0.5),
                Watering(plant: "b", when: at(3, 6), left: 0.5)]
    let early = Trophies.of(dawn, rooms: [], since: since, now: at(4, 12),
                            calendar: utc)
    check(early.reached[.earlyBird] == [at(3, 5)] && early.count(.earlyBird) == 1,
          "два полива одним утром — один день жаворонка")
    let night = [Watering(plant: "a", when: at(3, 2), left: 0.5)]
    check(Trophies.of(night, rooms: [], since: since, now: at(4, 12),
                      calendar: utc).reached[.nightOwl] == [at(3, 2)],
          "полив в два ночи — сова")
    let eves = [Watering(plant: "a", when: at(31, 23, month: 12, year: 2025),
                         left: 0.5),
                Watering(plant: "a", when: at(1, 10, month: 1), left: 0.5),
                Watering(plant: "a", when: at(31, 20, month: 12), left: 0.5)]
    let holidays = Trophies.of(eves, rooms: [], since: since,
                               now: at(31, 23, month: 12), calendar: utc)
    check(holidays.count(.newYear) == 2 && holidays.level(.newYear) == 1,
          "31 декабря и 1 января — один праздник, через год — второй")
    // Месяц без засухи: полив досуха 10 марта — отсчёт заново.
    let dry = [Watering(plant: "a", when: at(10, 12), left: 0)]
    let april = at(15, 12, month: 4)
    let clean = Trophies.of(dry, rooms: [], since: since, now: april,
                            calendar: utc)
    check(clean.reached[.noDrought] == [at(9, 12, month: 4)],
          "тридцать дней после засухи — девятого апреля")
    check("\(clean.count(.noDrought))", "36", "без засухи — тридцать шесть дней")
    let calm = Trophies.of([], rooms: [], since: since,
                           now: at(1, 12, month: 12), calendar: utc)
    check(calm.level(.noDrought) == 3
          && calm.reached[.noDrought]?[1] == at(30, 0, month: 5),
          "без засухи с марта — три месяца к концу мая, полгода к осени")
    // Растение сухое сейчас: высохло через срок после последнего полива.
    var parched = Plant.new(name: "Сухарик", species: "Фикус", dryingDays: 1,
                            id: "d", on: since, calendar: utc)
    parched.moisture = 0
    let water = dry + [Watering(plant: "d", when: at(1, 12, month: 4), left: 0.3)]
    let thirsty = Trophies.of(water, rooms: [Room(name: "Кухня", plants: [parched])],
                              since: since, now: april, calendar: utc)
    check(thirsty.level(.noDrought) == 0,
          "сухое растение сбивает отсчёт — месяца нет")
    check("\(thirsty.count(.noDrought))", "13",
          "высохло второго апреля: тринадцать дней без засухи")
    // Сад: десять растений и пять видов.
    let kinds = ["Монстера", "Кактус", "Фикус", "Орхидея", "Алоэ"]
    let plants = (0 ..< 10).map { index in
        Plant.new(name: "Р\(index)", species: kinds[index % 5],
                  dryingDays: 7, id: "p\(index)", on: since, calendar: utc)
    }
    let garden = Trophies.of([], rooms: [Room(name: "Зал", plants: plants)],
                             since: since, now: april, calendar: utc)
    check(garden.reached[.jungle] == [april, april],
          "десять растений — садик и джунгли")
    check(garden.reached[.botanist] == [april], "пять видов — ботаник")
    let small = Trophies.of([], rooms: [Room(name: "Зал",
                                             plants: Array(plants.prefix(4)))],
                            since: since, now: april, calendar: utc)
    check(small.level(.botanist) == 0 && small.count(.botanist) == 4,
          "четыре вида — ещё не ботаник")
    Season.stretch = stretch

    // Полка: первая сверка молча, дальше — праздник.
    let shelf = UserDefaults(suiteName: "sprout-awards-check")!
    shelf.removePersistentDomain(forName: "sprout-awards-check")
    let cabinet = Cabinet(store: shelf)
    cabinet.review(Trophies.of(Array(log.prefix(3)), rooms: [], since: since,
                               now: at(4, 12), calendar: utc))
    check(cabinet.level(.drops) == 1 && cabinet.level(.streak) == 1,
          "первая капля и три дня подряд на полке")
    check(cabinet.fresh.isEmpty, "первая сверка — без праздника")
    cabinet.review(trophies)
    check(cabinet.fresh.contains(Rank(.drops, 2))
          && cabinet.fresh.contains(Rank(.streak, 2)),
          "новые ступени ждут праздника")
    check(!cabinet.fresh.contains(Rank(.drops, 1)),
          "старая второй раз не празднуется")
    cabinet.deed(.feeder)
    cabinet.deed(.feeder)
    check(cabinet.fresh.filter { $0.award == .feeder }.count == 1
          && cabinet.level(.feeder) == 1,
          "две подкормки — одна ступень, до пятой подкормки второй нет")
    (3 ... 5).forEach { _ in cabinet.deed(.feeder) }
    check(cabinet.level(.feeder) == 2
          && cabinet.fresh.filter { $0.award == .feeder } == [Rank(.feeder, 2)],
          "пятая подкормка — вторая ступень вместо первой в очереди")
    cabinet.shown(Rank(.drops, 2))
    check(!cabinet.fresh.contains(Rank(.drops, 2)), "показанная уходит из очереди")
    let reopened = Cabinet(store: shelf)
    check(reopened.level(.drops) == 2 && reopened.level(.feeder) == 2
          && reopened.deeds[.feeder] == 5,
          "полка переживает перезапуск")
    check(reopened.date(Rank(.drops, 2)) == at(11, 12),
          "дата — когда условие выполнилось, а не когда заметили")
    check("\(reopened.total)", "7",
          "семь ступеней: две капли, две череды, меткость и две подкормки")
    check(reopened.latest.first == Rank(.feeder, 2), "свежая — наверху")
    cabinet.review(Trophies.of([], rooms: [], since: since, now: april,
                               calendar: utc))
    check(cabinet.level(.streak) == 2, "награды не отбираются")
    shelf.removePersistentDomain(forName: "sprout-awards-check")

    // Полка прежней сборки: награда — одна дата.
    let old = UserDefaults(suiteName: "sprout-awards-old")!
    old.removePersistentDomain(forName: "sprout-awards-old")
    old.set(["hundred": at(5, 12).timeIntervalSince1970,
             "firstDrop": at(1, 12).timeIntervalSince1970,
             "month": at(20, 12).timeIntervalSince1970,
             "traveler": at(2, 12).timeIntervalSince1970],
            forKey: "awards")
    let moved = Cabinet(store: old)
    check(moved.earned[.drops] == [at(1, 12), at(5, 12), at(5, 12)],
          "сто поливов — третья ступень; десятый полив — не позже сотого")
    check(moved.level(.streak) == 3 && moved.date(Rank(.streak, 1)) == at(20, 12),
          "месяц подряд — третья ступень череды")
    check(moved.level(.traveler) == 1 && moved.deeds[.traveler] == 1,
          "отъезд переехал вместе со счётом")
    check(Cabinet(store: old).level(.drops) == 3, "переезд сохранён")
    old.removePersistentDomain(forName: "sprout-awards-old")

    // Медаль: барельеф вида, прозрачные углы, металл ярче стали.
    let size = 96
    let kit = Botany.grow(.stock(.cactus), species: "Кактус")
    let relief = Emboss.relief(kit, size: size)
    let covered = relief.filter { $0 > 0 }
    check(!covered.isEmpty, "барельеф есть")
    check(covered.allSatisfy { $0 >= 0.35 && $0 <= 1 },
          "высоты барельефа — от 0.35 до 1")
    let share = Double(covered.count) / Double(size * size)
    check(share > 0.05 && share < 0.4, "растение занимает поле, а не всю медаль")
    var columns: [Int] = []
    for (index, value) in relief.enumerated() where value > 0 {
        columns.append(index % size)
    }
    let middle = Double(columns.min()! + columns.max()!) / 2
    check(abs(middle - Double(size) / 2) < 3, "растение по середине медали")
    let medal = Emboss.medal(relief, size: size, level: 3)
    check(medal.ink(at: 0, 0).w == 0, "угол картинки прозрачный")
    check(medal.ink(at: size / 2, size / 2).w == 1, "середина медали непрозрачная")
    let steel = Emboss.medal(relief, size: size, level: 3, earned: false)
    func warmth(_ picture: Picture) -> Float {
        let ink = picture.ink(at: size / 2, size * 3 / 4)
        return ink.x - ink.z
    }
    check(warmth(medal) > warmth(steel) + 0.1, "золото теплее стали")
    let radius = Float(size) / 2 - 1
    func raised(_ level: Int) -> Int {
        Emboss.ornament(level: level, size: size, radius: radius)
            .filter { $0 > 0 }.count
    }
    check(raised(1) < raised(2) && raised(2) < raised(3) && raised(3) < raised(5),
          "чем выше уровень, тем больше чеканки: звёзды, венок, ягоды")
    let top = Emboss.ornament(level: 1, size: size, radius: radius)
    let star = top[Int(Float(size) / 2 - 0.82 * radius) * size + size / 2]
    check(star > 0, "звезда — над растением, посередине")
    check(Emboss.flipped(Emboss.flipped(relief, size: size), size: size) == relief,
          "переворот дважды — как было")
    let flat = Emboss.normals([Float](repeating: 3, count: size * size),
                              size: size).ink(at: 5, 5)
    check(abs(flat.x - 0.5) < 0.01 && abs(flat.y - 0.5) < 0.01 && flat.z > 0.99,
          "ровное поле — ровная нормаль")
    let plate = Emboss.field(relief, size: size, level: 2, radius: radius)
    let bumps = Emboss.normals(plate.heights, size: size)
    var tilted = 0
    for y in 0 ..< size {
        for x in 0 ..< size where abs(bumps.ink(at: x, y).x - 0.5) > 0.1 {
            tilted += 1
        }
    }
    check(tilted > size * size / 50, "растение и чеканка видны на карте нормалей")
    let back = Emboss.back(size: size)
    check(back[Int(Float(size) / 2 - 0.82 * radius) * size + size / 2] < 3,
          "на обороте звезды нет")
    let room = Emboss.studio(width: 64)
    check(room.width == 64 && room.height == 32, "студия — развёртка два к одному")
    check(room.ink(at: 32, 1).x > room.ink(at: 32, 30).x + 0.3,
          "в студии светлый купол и тёмный пол")
    check(Award.Group.allCases.flatMap(\.awards).count == Award.allCases.count,
          "каждая награда — в своей группе")
}

print("диагностика по фото:")
do {
    let side = 40
    /// Снимок: верх и низ растения своими цветами, всё в маске.
    func picture(_ top: (UInt8, UInt8, UInt8), _ bottom: (UInt8, UInt8, UInt8),
                 split: Double = 0.66) -> [UInt8] {
        var out = [UInt8]()
        for y in 0 ..< side {
            let tone = Double(y) < Double(side) * split ? top : bottom
            for _ in 0 ..< side { out += [tone.0, tone.1, tone.2, 255] }
        }
        return out
    }
    let full = [UInt8](repeating: 255, count: side * side)
    let hue = Symptoms.hsv(0, 255, 0)
    check(hue.0 == 120 && hue.1 == 1 && hue.2 == 1, "зелёный — 120°")
    check(Symptoms.hsv(255, 0, 0).0 == 0, "красный — 0°")
    let green = Symptoms.read(rgba: picture((60, 160, 60), (60, 160, 60)),
                              mask: full, width: side, height: side)
    check(green.green > 0.95 && green.covered >= Symptoms.enough,
          "зелёное растение — зелень")
    let potted = Symptoms.read(rgba: picture((60, 160, 60), (150, 80, 40)),
                               mask: full, width: side, height: side)
    check(potted.brown < 0.05, "терракотовый горшок внизу не считается сухими листьями")
    let fern = plantNamed("Папоротник", moisture: 0.5, dryingDays: 5)
    check(Finding.diagnose(green, plant: fern, log: []).map(\.kind) == [.healthy],
          "здоровое — так и сказано")
    check(Finding.diagnose(Symptoms(green: 1, covered: 10), plant: fern,
                           log: []).map(\.kind) == [.unclear],
          "растения почти не видно — просим переснять")
    let yellow = Symptoms.read(rgba: picture((220, 200, 40), (60, 160, 60),
                                             split: 0.3),
                               mask: full, width: side, height: side)
    check(yellow.yellow > 0.3, "жёлтое — пожелтение")
    let early = (0 ..< 6).map {
        Watering(plant: "Папоротник", when: Date(timeIntervalSince1970: Double($0)),
                 left: 0.7)
    }
    check(Finding.diagnose(yellow, plant: fern, log: early).first?.kind
            == .overwatered,
          "желтеет, а поливают по мокрой земле — перелив")
    let parched = (0 ..< 6).map {
        Watering(plant: "Папоротник", when: Date(timeIntervalSince1970: Double($0)),
                 left: 0)
    }
    check(Finding.diagnose(yellow, plant: fern, log: parched).first?.kind
            == .underwatered,
          "желтеет, а земля пересыхает — недолив")
    var hungry = fern
    hungry.care = Care(feedEvery: 14, sinceFed: 40)
    check(Finding.diagnose(yellow, plant: hungry, log: []).first?.kind == .hungry,
          "желтеет, а подкормка давно просрочена — голодает")
    // Два одинаковых разбора одного снимка не спорят: «Без изменений».
    let firstLook = Diagnosis(Finding.diagnose(yellow, plant: hungry, log: []),
                              at: Date(timeIntervalSince1970: 0))
    let secondLook = Diagnosis(Finding.diagnose(yellow, plant: hungry, log: []),
                               at: Date(timeIntervalSince1970: 86400))
    check(Diagnosis.changes(from: firstLook, to: secondLook)
            == ["Без изменений"],
          "одинаковый снимок — «Без изменений», а не противоречие")
    check(Diagnosis.changes(from: nil, to: firstLook).isEmpty,
          "первый разбор — сравнивать не с чем")
    let was = Diagnosis([Finding(kind: .yellowing, confidence: 0.9)])
    let now = Diagnosis([Finding(kind: .hungry, confidence: 0.9)])
    let moved = Diagnosis.changes(from: was, to: now)
    check(moved.count == 2 && moved[0].hasPrefix("Появилось")
            && moved[1].hasPrefix("Прошло"),
          "новая беда — «Появилось», прежняя — «Прошло»")
    check(Diagnosis([Finding(kind: .spots, confidence: 0.2)]).sureness
            == .unsure,
          "слабая находка — не уверенный разбор")
    let brown = Symptoms.read(rgba: picture((140, 80, 30), (60, 160, 60),
                                            split: 0.4),
                              mask: full, width: side, height: side)
    let crisp = Finding.diagnose(brown, plant: fern, log: [],
                                 climate: Climate(temperature: 24, humidity: 0.2,
                                                  symbol: "", taken: Date()))
    check(crisp.first?.kind == .crispy && !crisp.first!.tips.isEmpty,
          "бурые края в сухом воздухе — с советами")
    let white = Symptoms(green: 0.6, white: 0.15, covered: 1_000)
    let lily = Plant.new(name: "Белла", species: "Спатифиллум", dryingDays: 5,
                         id: "l")
    // У «fern» выше вид «x» — по нему модель не узнать, и он сошёл бы за
    // спатифиллум; нужен настоящий папоротник.
    let frond = Plant.new(name: "Нефрон", species: "Папоротник", dryingDays: 5,
                          id: "n")
    check(Finding.diagnose(white, plant: frond, log: []).contains { $0.kind == .powder }
          && !Finding.diagnose(white, plant: lily, log: []).contains { $0.kind == .powder },
          "белое у спатифиллума — скорее цветки, а не налёт")
    check(Finding.diagnose(Symptoms(green: 0.2, pale: 0.6, covered: 1_000),
                           plant: fern, log: []).first?.kind == .pale,
          "бледная зелень — мало света")
    let middle = Symptoms.read(rgba: picture((60, 160, 60), (60, 160, 60)),
                               mask: nil, width: side, height: side)
    check(middle.covered > 0 && middle.green > 0.9,
          "без маски — середина кадра")
}

print("план лечения:")
do {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    func day(_ days: Double) -> Date {
        start.addingTimeInterval(days * 86_400 / Garden.speed)
    }
    func finding(_ kind: Finding.Kind) -> Finding {
        Finding(kind: kind, confidence: 0.7)
    }
    let frond = Plant.new(name: "Нефрон", species: "Папоротник", dryingDays: 5,
                          id: "tr")
    check(Treatment.plan([finding(.healthy)], plant: frond, now: start) == nil
          && Treatment.plan([finding(.unclear)], plant: frond, now: start) == nil,
          "здоров или не разглядеть — плана нет")
    check(finding(.pale).tips == finding(.pale).advice.map { Lang.text($0.key) }
          && finding(.crispy).tips.count == 2,
          "советы на карточке — те же, что в плане")

    let dry = Treatment.plan([finding(.crispy)], plant: frond, now: start)!
    let mistKey = finding(.crispy).advice[0].key
    let mists = dry.steps.filter { $0.advice == mistKey }
    check(mists.map(\.due) == [0, 3, 6, 9, 12].map(day)
          && mists.map(\.round) == [1, 2, 3, 4, 5]
          && mists.allSatisfy { $0.rounds == 5 },
          "опрыскивание — по сроку вида, раз в 3 дня, не больше пяти раз")
    check(dry.steps.map(\.id).prefix(2) == ["crispy-0-1", "crispy-1-1"],
          "в один день — по порядку советов")
    check(dry.steps.last?.id == "check" && dry.steps.last?.due == day(14),
          "последним — снова снимок через две недели сада")
    check(dry.kinds == ["crispy"] && dry.total == 7 && dry.started == start,
          "что лечим и сколько шагов")
    check(dry.steps[1].title == finding(.crispy).tips[1],
          "шаг — слово в слово совет находки")

    let cactus = Plant.new(name: "Ёж", species: "Кактус", dryingDays: 30,
                           id: "cx")
    let prickly = Treatment.plan([finding(.crispy)], plant: cactus, now: start)!
    check(prickly.steps.filter { $0.advice == mistKey }.map(\.due)
            == [0, 7, 14].map(day),
          "вид без опрыскивания — раз в неделю")
    var tuned = frond
    var care = Care.usual(for: .fern)
    care.set(.mist, every: 5)
    tuned.care = care
    check(Treatment.plan([finding(.crispy)], plant: tuned, now: start)!.steps
            .filter { $0.advice == mistKey }.map(\.due) == [0, 5, 10].map(day),
          "свой срок опрыскивания — главнее срока вида")
    let pale = Treatment.plan([finding(.pale)], plant: frond, now: start)!
    check(pale.steps.map(\.due) == [day(0), day(0), day(14), day(14)]
          && pale.steps.filter { $0.rounds == 2 }.count == 2,
          "поворот — «раз в пару недель»: сразу и через 14 дней")
    let both = Treatment.plan([finding(.overwatered), finding(.yellowing),
                               finding(.healthy)], plant: frond, now: start)!
    check(both.kinds == ["overwatered", "yellowing"] && both.total == 5,
          "несколько находок — шаги всех, проверка одна")

    var plan = dry
    check(plan.done == 0 && plan.next?.id == "crispy-0-1"
          && plan.due(at: start).count == 2 && plan.active && !plan.complete,
          "в начале: ничего не сделано, два шага сразу")
    plan.mark("crispy-0-1", done: true, at: start)
    plan.mark("crispy-1-1", done: true, at: start)
    check(plan.done == 2 && plan.next?.id == "crispy-0-2"
          && plan.due(at: start).isEmpty && plan.due(at: day(3)).count == 1,
          "сделанное не ждёт; следующий — через срок")
    plan.mark("crispy-1-1", done: true, at: day(5))
    check(plan.steps.first { $0.id == "crispy-1-1" }?.done == start,
          "повторная отметка не сдвигает дату")
    plan.mark("crispy-0-1", done: false)
    check(plan.done == 1 && plan.next?.id == "crispy-0-1", "отметку можно снять")
    plan.mark("нет такого", done: true)
    check(plan.done == 1, "чужой шаг — ничего")
    for step in plan.steps { plan.mark(step.id, done: true, at: day(14)) }
    check(plan.complete && plan.next == nil, "всё сделано")
    plan.cure(at: day(15))
    plan.cure(at: day(20))
    check(!plan.active && plan.cured == day(15), "вылечено — один раз")
    check(Treatment.when(start, from: start), "пора", "срок пришёл")
    check(Treatment.when(day(0.5), from: start), "сегодня", "меньше дня")
    check(Treatment.when(day(1), from: start), "через 1 день", "через день")
    check(Treatment.when(day(3), from: start), "через 3 дня", "через три дня")
    check(dry.steps[0].count ?? "", "1 из 5", "который раз из скольких")

    let data = try! JSONEncoder().encode(dry)
    check(try! JSONDecoder().decode(Treatment.self, from: data) == dry,
          "план пишется и читается")
    let bare = try? JSONDecoder().decode(Treatment.self,
        from: Data(#"{"steps":[{"id":"x"}]}"#.utf8))
    check(bare?.steps.first?.rounds == 1 && bare?.kinds == []
          && bare?.cured == nil,
          "план с пропусками — по умолчанию, а не ошибка")
    let old = try? JSONDecoder().decode(Plant.self, from: Data(#"""
        {"id":"o","name":"Старичок","species":"Фикус","moisture":0.5,
         "dryingDays":7,"addedOn":{"year":2024,"month":1,"day":1},
         "photo":"monstera"}
        """#.utf8))
    check(old != nil && old?.treatment == nil,
          "растение прежней сборки читается — без плана")

    var sick = frond
    sick.treatment = dry
    let ward = [Room(name: "Кухня", plants: [sick, cactus])]
    let remedy = Reminder.remedy(in: ward, now: start)
    check(remedy?.step.id == "crispy-0-2"
          && round2(remedy?.after ?? 0) == round2(3 * 86_400 / Garden.speed),
          "напоминание — о ближайшем шаге впереди")
    check(remedy.map { Reminder.title(for: $0) } ?? "", "Лечение: «Нефрон»",
          "заголовок напоминания")
    check(remedy.map { Reminder.text(for: $0) } ?? "",
          finding(.crispy).tips[0] + " · 2 из 5", "текст — шаг и который раз")
    var healed = sick
    healed.treatment?.cure(at: start)
    check(Reminder.remedy(in: [Room(name: "Кухня", plants: [healed])],
                          now: start) == nil,
          "вылеченное не напоминает")

    let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("sprout-cure-\(UUID().uuidString)")
    try! FileManager.default.createDirectory(at: folder,
                                             withIntermediateDirectories: true)
    Store.testing = folder
    defer {
        Store.testing = nil
        try? FileManager.default.removeItem(at: folder)
    }
    let yard = Garden(first: Seed.state)
    yard.rooms = [Room(name: "Кухня", plants: [frond])]
    yard.treat("tr", dry)
    var now = yard.plant(id: "tr")!
    check(now.treatment == dry && now.tended != nil && now.edited == nil,
          "план — правка ухода, а не растения")
    yard.treatmentShot("tr", file: "do.jpg", after: false)
    yard.treatmentShot("tr", file: "posle.jpg", after: true)
    now = yard.plant(id: "tr")!
    check(now.files == ["do.jpg", "posle.jpg"]
          && Family.photos(yard.rooms).contains("posle.jpg"),
          "снимки «до» и «после» — файлы растения и общего сада")
    yard.step("tr", "crispy-0-1", done: true)
    yard.cure("tr")
    now = yard.plant(id: "tr")!
    check(now.treatment?.done == 1 && now.treatment?.active == false,
          "шаг отмечен, растение вылечено")
    yard.untreat("tr")
    check(yard.plant(id: "tr")!.treatment == nil, "план убран")

    // Общий сад: план едет с растением и сливается по отметке ухода.
    let kitchen = Room(name: "Кухня", plants: [frond], key: "kitchen", rank: 1)
    var mine = [kitchen]
    var log: [Watering] = []
    var book = Family.Book()
    var theirs = frond
    theirs.treatment = dry
    theirs.treatment?.after = "../escape.jpg"
    theirs.tended = day(1)
    var arrival = Family.Arrival()
    arrival.plants = [Family.body(theirs, in: kitchen, at: day(1))]
    _ = Family.apply(arrival, to: &mine, log: &log, book: &book, me: "me",
                     now: day(1))
    var merged = mine[0].plants[0]
    check(merged.treatment?.steps == dry.steps && merged.tended == day(1),
          "чужой план пришёл с растением")
    check(merged.treatment?.after == nil, "чужое имя снимка — только простое")
    mine[0].plants[0].treatment?.mark("crispy-0-1", done: true, at: day(2))
    mine[0].plants[0].tended = day(2)
    _ = Family.apply(arrival, to: &mine, log: &log, book: &book, me: "me",
                     now: day(3))
    merged = mine[0].plants[0]
    check(merged.treatment?.done == 1, "своя отметка новее — остаётся")
    theirs.treatment?.cure(at: day(4))
    theirs.tended = day(4)
    arrival.plants = [Family.body(theirs, in: kitchen, at: day(4))]
    _ = Family.apply(arrival, to: &mine, log: &log, book: &book, me: "me",
                     now: day(4))
    check(mine[0].plants[0].treatment?.active == false,
          "вылечили на другом телефоне — вылечено и здесь")

    check(Award.healer.deed && Award.healer.group == .care
          && Award.healer.title(1) == "Врач растений",
          "награда «Врач растений» — разовое дело заботы")
}

print("портреты растений:")
do {
    let yard = Garden(first: Seed.state)
    yard.rooms = Seed.rooms
    let id = yard.rooms[0].plants[0].id
    check(yard.plant(id: id)!.cover == nil,
          "у макетного растения обложки нет — рисунок вида")
    let roster = yard.roster
    yard.portray(id, file: "portrait-a.jpg")
    check(yard.plant(id: id)!.cover ?? "", "portrait-a.jpg",
          "портрет встаёт обложкой")
    check(yard.roster > roster, "виджет пересоберёт картинки")
    var shot = yard.plant(id: id)!
    shot.shot = "shot.jpg"
    check(shot.cover ?? "", "portrait-a.jpg", "портрет важнее своего фото")
    check(shot.files == ["shot.jpg", "portrait-a.jpg"],
          "с растением уходят и фото, и портрет")
    yard.portray(id, file: "portrait-b.jpg")
    check(yard.plant(id: id)!.portrait ?? "", "portrait-b.jpg",
          "новый портрет сменяет прежний")
    yard.unportray(id)
    check(yard.plant(id: id)!.portrait == nil
          && yard.plant(id: id)!.cover == nil,
          "«Вернуть фото» — снова своё фото или рисунок")
    yard.portray("gone", file: "portrait-c.jpg")
    check(yard.plant(id: "gone") == nil, "ушедшему растению портрет не нужен")
    let old = try! JSONEncoder().encode(Seed.rooms[0].plants[0])
    check(try! JSONDecoder().decode(Plant.self, from: old).portrait == nil,
          "сад прежней сборки читается без портрета")
    var drawn = Seed.rooms[0].plants[0]
    drawn.portrait = "p.jpg"
    let back = try! JSONDecoder().decode(
        Plant.self, from: JSONEncoder().encode(drawn))
    check(back.portrait ?? "", "p.jpg", "портрет переживает запуск")
    func concepts(_ species: String) -> [String] {
        Portrait.concepts(for: Plant.new(name: "Укроп", species: species,
                                         dryingDays: 7))
    }
    check(concepts("Монстера") == ["monstera"], "вид — по-английски")
    check(concepts("Толстянка") == ["jade plant"], "толстянка — не камень")
    check(concepts("Шмыгля") == ["Шмыгля"], "незнакомый вид — как вписан")
    check(concepts(" ") == ["houseplant"], "без вида — просто растение")
    check(Portrait.concepts(owner: " Лера ", photo: false)
          == ["Лера", "gardener"], "хозяин без фото — по имени")
    check(Portrait.concepts(owner: "", photo: false) == ["gardener"],
          "безымянный — садовод")
    check(Portrait.concepts(owner: "Лера", photo: true).isEmpty,
          "с фото — портрет по снимку")
}

print("спросить сад:")
do {
    let kept = (Season.stretch, Climate.stretch, Season.growing)
    Season.stretch = 1
    Climate.stretch = 1
    Season.growing = true
    defer {
        Season.stretch = kept.0
        Climate.stretch = kept.1
        Season.growing = kept.2
    }
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC")!
    let now = utc.date(from: DateComponents(year: 2026, month: 9, day: 30,
                                            hour: 12))!
    var baksik = plantNamed("Баксик", moisture: 0, dryingDays: 9)
    baksik.species = "Монстера"
    var pr = plantNamed("Пр", moisture: 0.14, dryingDays: 7)
    pr.species = "Фикус"
    pr.care = Care(feedEvery: 14, sinceFed: 14)
    var tapok = plantNamed("Тапок", moisture: 1, dryingDays: 9)
    tapok.species = "Хлорофитум"
    tapok.note = "Любит север"
    let twin = Plant(id: "twin", name: "Баксик", species: "Кактус",
                     moisture: 0.5, dryingDays: 20,
                     addedOn: DateComponents(year: 2024, month: 1, day: 1))
    let rooms = [Room(name: "Спальня", plants: [baksik, pr]),
                 Room(name: "Кухня", plants: [tapok, twin])]

    let overview = Sage.overview(rooms, now: now, calendar: utc)
    check(overview.contains("4 plants in 2 rooms"),
          "обзор: сколько растений и комнат")
    check(overview.contains(
        "Needs water today: \"Баксик\" (Спальня), \"Пр\" (Спальня)."),
          "обзор: кого полить сегодня — с комнатой; Пр с 14 % — сегодня")
    check(overview.contains("Needs water tomorrow: nobody."),
          "обзор: сухое растение не попадает в «завтра»")
    check(!overview.contains("Needs water today: nobody"),
          "при растении с 14 % «никого» не скажется")
    check(overview.contains("Care due now: \"Пр\" — feeding"),
          "обзор: подошедший уход")
    check(overview.contains(
        "Кухня: \"Тапок\" Хлорофитум, 100% moisture, "
            + "status \"Влажно — не поливать\", \"Полив примерно через 9 дней\""),
          "обзор: строка растения — статус и срок словами движка")
    check(Sage.overview([], now: now, calendar: utc).contains("empty"),
          "пустой сад — так и сказано")
    let crowd = [Room(name: "Спальня", plants: (0 ... Sage.listed).map {
        plantNamed("П\($0)", moisture: 1, dryingDays: 7)
    })]
    check(!Sage.overview(crowd, now: now, calendar: utc).contains("moisture"),
          "большой сад — в комнатах одни клички: окно модели маленькое")

    let log = [Watering(plant: "Пр", when: now.addingTimeInterval(-86_400)),
               Watering(plant: "Пр", when: now.addingTimeInterval(-4 * 86_400))]
    let card = Sage.details("Пра", in: rooms, log: log, now: now,
                            calendar: utc)
    check(card.hasPrefix("\"Пр\": species Фикус, room Спальня"),
          "подробности: кличка в падеже находится")
    check(card.contains("Status: \"Сухо — полить сегодня\"; \"Полить сегодня\"."),
          "подробности: статус и срок — словами движка, не «завтра»")
    check(card.contains("Last watered: yesterday (September 29, 2026).")
          && card.contains("waterings recorded: 2."),
          "подробности: последний полив и сколько всего")
    check(card.contains("Last waterings: September 29, 2026; "
                        + "September 26, 2026."),
          "подробности: последние поливы датами")
    check(card.contains("Feeding: every 14 days; due now."),
          "подробности: подкормка подошла")
    let quiet = Sage.details("«тапок»", in: rooms, log: log, now: now,
                             calendar: utc)
    check(quiet.contains("Last watered: not recorded"),
          "поливов не было — так и сказано")
    check(quiet.contains("The owner's note: \"Любит север\""),
          "подробности: заметка хозяина")
    check(Sage.details("Баксик", in: rooms, log: [], now: now, calendar: utc)
            .hasPrefix("There are 2 plants"), "тёзки — оба")
    check(Sage.find("Баксик", in: rooms, focus: "twin").map(\.id) == ["twin"],
          "среди тёзок — растение, с которого открыт лист")
    check(Sage.find(" ", in: rooms, focus: "Тапок").map(\.id) == ["Тапок"],
          "без клички — растение листа")
    check(Sage.find("монстеру", in: rooms).map(\.id) == ["Баксик"],
          "вид вместо клички находит монстер сада")
    check(Sage.details("Кузя", in: rooms, log: [], now: now, calendar: utc)
            .contains("There is no plant \"Кузя\""),
          "нет такого — так и сказано, с кличками сада")

    check(Sage.prompts(about: nil) == ["Кого полить сегодня?"],
          "подсказка без растения — общая")
    check(Sage.prompts(about: tapok) == [
        "Кого полить сегодня?",
        "Почему желтеют листья у растения «Тапок»?",
        "Как пересадить растение «Тапок»?",
    ], "подсказки о растении — кличка в кавычках, без склонения")
    check(Sage.example(in: rooms)?.id == "Баксик",
          "с главной подсказки — о самом сухом")
    check(Sage.question("  Когда поливать?\n") == "Когда поливать?",
          "вопрос — без пробелов по краям")
    check(Sage.question(" \n ") == nil, "пустой — не вопрос")
    check(Sage.question(String(repeating: "а", count: 900))?.count
          == Sage.longest, "длинный вопрос обрезается")
    let told = Sage.instructions(language: "Russian", focus: tapok)
    check(told.contains("Always answer in Russian")
          && told.contains("\"Тапок\" (Хлорофитум)")
          && told.contains("\"Спросить о растении\" button")
          && told.contains("Never advise watering a plant whose status is wet"),
          "наставление: язык, растение листа, вход по фото и правило полива")
    check(!Sage.instructions(language: "Russian", focus: nil)
            .contains("opened this chat"), "с главной — без растения")
}

print("ИИ: один рассказ о растении и проверка ответа:")
do {
    // Фикстура приёмки T-10: Баксик, 89 % по датчику, жёлтые листья.
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC")!
    let now = utc.date(from: DateComponents(year: 2026, month: 9, day: 30,
                                            hour: 12))!
    var baksik = plantNamed("Баксик", moisture: 0.89, dryingDays: 9)
    baksik.species = "Монстера"
    baksik.sensor = Sensor(kind: .flora, id: "s", name: "Flower care")
    baksik.sensor?.last = Reading(moisture: 40, when: now)
    baksik.source = .sensor
    check(baksik.status == .wet && !baksik.estimated,
          "фикстура: влажно, по датчику")
    let rooms = [Room(name: "Спальня", plants: [baksik])]
    let log = (1 ... 7).map {
        Watering(plant: baksik.id,
                 when: now.addingTimeInterval(-Double($0) * 3 * 86_400))
    }
    let told = Sage.context(baksik, room: "Спальня", log: log, now: now,
                            calendar: utc)
    check(told.hasPrefix("\"Баксик\": species Монстера, room Спальня."),
          "рассказ: вид и комната")
    check(told.contains("Soil moisture 89%, measured by a soil sensor."),
          "рассказ: влажность и её источник")
    check(told.contains("Status: \"Влажно — не поливать\""),
          "рассказ: статус словами движка")
    check(told.contains("Last watered: 3 days ago (September 27, 2026)."),
          "рассказ: дата последнего полива")
    check(told.components(separatedBy: "Last waterings: ")[1]
            .components(separatedBy: "; ").count == 5,
          "рассказ: пять последних поливов, не семь")
    check(told.contains("Do not advise watering \"Баксик\" now"),
          "рассказ: при wet — не советовать полив")
    check(!told.contains("approximate"), "датчик — без оговорки о расчёте")
    var guessed = baksik
    guessed.source = .estimate
    check(Sage.context(guessed, room: nil, log: [], now: now, calendar: utc)
            .contains("say it is approximate"),
          "расчётная влажность — с оговоркой")

    // Оба режима знают о растении одно и то же.
    let findings = [Finding(kind: .yellowing, confidence: 0.6)]
    let photo = Sage.diagnosis(findings, plant: baksik, room: "Спальня",
                               log: log, language: "Russian", now: now,
                               calendar: utc)
    let chat = Sage.instructions(language: "Russian", focus: baksik,
                                 rooms: rooms, log: log, now: now,
                                 calendar: utc)
    check(photo.contains(told) && chat.contains(told),
          "«Что с ним?» и «Спросить сад» получают один рассказ")
    check(photo.contains(Sage.rule) && chat.contains(Sage.rule),
          "в обоих режимах — правило не советовать полив при wet/ok")

    // Проверка ответа: модель всё же велит полить влажный Баксик.
    let wet = "Сейчас земля влажная (89%): с поливом подождите."
    let bad = "Листья желтеют от нехватки воды. Полейте Баксика как следует. "
        + "Уберите жёлтые листья.\nПоливайте чаще."
    check(Sage.screen(bad, plant: baksik), "Листья желтеют от нехватки "
          + "воды. " + wet + " Уберите жёлтые листья.",
          "совет полить при wet — заменён, повтор убран")
    let good = "Не поливайте пока Баксика. Уберите жёлтые листья."
    check(Sage.screen(good, plant: baksik), good,
          "«не поливайте» — не совет полить")
    check(Sage.screen("Полейте его.", plant: nil), "Полейте его.",
          "без растения — как есть")
    var dry = baksik
    dry.moisture = 0.1
    check(Sage.screen("Полейте его.", plant: dry), "Полейте его.",
          "сухому совет полить оставлен")
    check(Sage.screen("Water it today.", plant: baksik), wet,
          "по-английски тоже")
    check(Sage.subject("Почему желтеют листья у Баксика?", in: rooms,
                       focus: nil)?.id == baksik.id,
          "о ком вопрос — кличка в падеже")
    check(Sage.subject("Кого полить?", in: rooms, focus: baksik.id)?.id
            == baksik.id, "без клички — растение листа")

    check(Sureness(0.9).word, "Похоже на то", "уверенность: похоже")
    check(Sureness(0.5).word, "Возможно", "уверенность: возможно")
    check(Sureness(0.2).word, "Не уверен", "уверенность: не уверен")
    check(Sureness(0.5).species("Монстера"),
          "Возможно, это Монстера. Поправьте, если не так.",
          "вид в «Добавить» — словами, без процента")
}

print("датчики влажности:")
do {
    let bytes: [UInt8] = [0xEA, 0x00, 0x00, 0xD2, 0x04, 0x00, 0x00, 38,
                          0xFA, 0x00, 0, 0, 0, 0, 0, 0]
    let reading = Flora.reading(bytes, battery: 82,
                                at: Date(timeIntervalSince1970: 0))
    check(reading?.moisture == 38 && reading?.temperature == 23.4
          && reading?.light == 1234 && reading?.fertility == 250
          && reading?.battery == 82,
          "Flower Care: влажность, градусы, свет, удобрения")
    let frost: [UInt8] = [0xCE, 0xFF, 0, 0, 0, 0, 0, 12, 0, 0]
    check(Flora.reading(frost)?.temperature == -5, "мороз — со знаком")
    check(Flora.reading([0xAA, 0xBB] + [UInt8](repeating: 0, count: 14)) == nil,
          "не в режиме «сейчас» — показаний нет")
    check(Flora.reading([1, 2, 3]) == nil, "обрывок не читается")
    check(Flora.reading([0, 0, 0, 0, 0, 0, 0, 180, 0, 0]) == nil,
          "влажности больше ста процентов не бывает")
    check(Flora.battery([82, 0x2B, 0x33]) == 82 && Flora.battery([200]) == nil,
          "заряд — первым байтом")
    check(Flora.named("Flower care") && Flora.named("Grow Care Garden")
          && !Flora.named("Mi Smart Band") && !Flora.named(nil),
          "датчик узнаётся по имени")
    var sensor = Sensor(kind: .flora, id: "a", name: "Flower care")
    check(round2(sensor.level(30)), "0.50", "середина шкалы — половина воды")
    check(sensor.level(5) == 0 && sensor.level(70) == 1, "за метками — край")
    check(sensor.poured(from: 16, to: 40) && !sensor.poured(from: 30, to: 35),
          "подскок больше трети шкалы — полили")
    sensor.dry = 30
    sensor.wet = 32
    check(round2(sensor.level(30)), "0.50", "слипшиеся метки — обычная шкала")
    check(Sensor.distance(-55) == "Рядом" && Sensor.distance(-70) == "Рядом"
          && Sensor.distance(-85) == "Далеко",
          "одинаковые датчики — «Рядом / Далеко», а не децибелы")

    let yard = Garden(first: Seed.state)
    var fern = plantNamed("Папоротник", moisture: 1, dryingDays: 7)
    fern.sensor = Sensor(kind: .flora, id: "a", name: "Flower care")
    yard.rooms = [Room(name: "Спальня", plants: [fern])]
    let base = yard.log.count
    let early = Date(timeIntervalSince1970: 1_800_000_000)
    check(!yard.sense("Папоротник", Reading(moisture: 20, when: early)),
          "первое показание — не полив")
    check(round2(yard.plant(id: "Папоротник")!.moisture), "0.17",
          "влажность растения — с датчика")
    let later = early.addingTimeInterval(5 * 3_600)
    check(yard.sense("Папоротник", Reading(moisture: 44, when: later))
          && yard.log.count == base + 1
          && round2(yard.log.last?.left ?? -1) == "0.17",
          "подскок — полив сам лёг в журнал, с тем, сколько было воды")
    check(!yard.sense("Папоротник", Reading(moisture: 15, when: early))
          && yard.plant(id: "Папоротник")?.sensor?.last?.moisture == 44,
          "запоздавшее показание датчика не заменяет новое")
    _ = yard.water("Папоротник", at: later.addingTimeInterval(3_600 * 20), anyway: true)
    _ = yard.sense("Папоротник", Reading(moisture: 18,
                                         when: later.addingTimeInterval(3_600 * 19)))
    check(!yard.sense("Папоротник", Reading(moisture: 45,
                                            when: later.addingTimeInterval(3_600 * 21)))
          && yard.log.count == base + 2,
          "полили кнопкой — датчик второй раз не записывает")
    yard.mark("Папоротник", dry: false)
    check(yard.plant(id: "Папоротник")!.sensor?.wet == 45
          && yard.plant(id: "Папоротник")!.moisture == 1,
          "«только что полил» — метка шкалы по показанию")
    let file = try! JSONEncoder().encode(yard.plant(id: "Папоротник")!)
    let back = try! JSONDecoder().decode(Plant.self, from: file)
    check(back.sensor?.last?.moisture == 45, "датчик ложится в файл сада")
    let sensed = later.addingTimeInterval(3_600 * 40)
    _ = yard.sense("Папоротник", Reading(moisture: 15, when: sensed))
    check(yard.sense("Папоротник", Reading(moisture: 44,
                                           when: sensed.addingTimeInterval(60))),
          "датчик заметил полив")
    let sensedCount = yard.log.count
    yard.water("Папоротник", at: sensed.addingTimeInterval(6 * 60), anyway: true)
    check(yard.log.count == sensedCount,
          "датчик записал, через пять минут нажали «Полить» — одна запись")
    yard.water("Папоротник", at: sensed.addingTimeInterval(12 * 60), anyway: true)
    check(yard.log.count == sensedCount + 1, "через одиннадцать — вторая")

    // Гость общего сада стереть его не может и в обход экрана.
    check(!yard.erase(guest: true) && yard.plantCount == 1,
          "гость сад не стирает")
    yard.link("Папоротник", sensor: nil)
    check(yard.plant(id: "Папоротник")!.sensor == nil, "датчик отвязали")
}

print("экспорт журнала:")
do {
    let rooms = [Room(name: "Кухня", plants: [
        plantNamed("Баксик", moisture: 0.5, dryingDays: 6),
        plantNamed("=1+1", moisture: 0.5, dryingDays: 6),
    ])]
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let log = [
        Watering(plant: "=1+1", when: start.addingTimeInterval(60)),
        Watering(plant: "Баксик", when: start, left: 0.234, by: "Маша, \"мама\""),
        Watering(plant: "ушёл", when: start.addingTimeInterval(120)),
    ]
    let rows = Export.rows(log, places: Export.places(rooms))
    check(rows.map(\.plant) == ["Баксик", "=1+1", "ушёл"]
          && rows[0].room == "Кухня" && rows[0].moistureBefore == 23
          && rows[2].room == nil,
          "журнал — по порядку, с комнатой; растения нет — номером")
    let csv = Export.csv(rows)
    let lines = csv.dropFirst().components(separatedBy: "\r\n")
    check(csv.hasPrefix("\u{FEFF}") && lines.count == 5 && lines[4].isEmpty,
          "CSV: метка UTF-8, заголовок, три строки, CRLF")
    check(lines[1].contains("\"Маша, \"\"мама\"\"\"")
          && lines[1].contains(",23,"),
          "CSV: запятая и кавычки — в кавычках")
    check(lines[2].contains(",'=1+1,"), "CSV: формула — с апострофом")
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let back = try! decoder.decode([Export.Row].self, from: Export.json(rows))
    check(back == rows,
          "JSON читается обратно")
}

print("погода:")
do {
    check(round2(Climate.pace(temperature: 22, humidity: 0.5, outdoor: false)),
          "1.00", "комнатная погода — срок как записан")
    check(round2(Climate.pace(temperature: 32, humidity: 0.5, outdoor: true)),
          "1.20", "на балконе в +32 сохнет на пятую часть быстрее")
    check(round2(Climate.pace(temperature: 32, humidity: 0.5, outdoor: false)),
          "1.10", "в квартире — вполовину")
    check(round2(Climate.pace(temperature: 32, humidity: 0.2, outdoor: false)),
          "1.16", "сухой воздух торопит ещё")
    check(round2(Climate.pace(temperature: -5, humidity: 0.95, outdoor: true)),
          "0.65", "мороз и сырость — не медленнее чем на треть")
    let now = Date()
    let hot = Climate(temperature: 33, humidity: 0.3, symbol: "sun.max.fill",
                      taken: now)
    let cold = Climate(temperature: 8, humidity: 0.85, symbol: "cloud.rain",
                       taken: now)
    check(hot.line() ?? "—", "Жарко: земля сохнет быстрее", "жара — строкой")
    check(cold.line(outdoor: true) ?? "—",
          "Прохладно за окном: земля сохнет медленнее",
          "холод — строкой")
    check(Climate(temperature: 23, humidity: 0.5, symbol: "", taken: now)
            .line() == nil, "обычная погода молчит")
    check(hot.degrees == "+33°" && cold.degrees == "+8°"
          && Climate(temperature: -3.4, humidity: 0.5, symbol: "", taken: now)
            .degrees == "-3°", "градусы со знаком")
    check(Climate.outdoor("Балкон") && Climate.outdoor("Застеклённая лоджия")
          && !Climate.outdoor("Спальня") && !Climate.outdoor("Кухня"),
          "балкон и лоджия — под открытым небом, спальня — нет")
    var stale = hot
    stale.taken = now.addingTimeInterval(-7 * 3_600)
    Climate.settle(stale, on: true, now: now)
    check(Climate.stretch == 1 && Climate.boost == 1,
          "погода старше шести часов не учитывается")
    Climate.settle(hot, on: false, now: now)
    check(Climate.stretch == 1, "выключенная погода не учитывается")
    Climate.settle(hot, on: true, now: now)
    check(Climate.stretch < 1 && Climate.boost > 1,
          "жара — срок короче, на балконе ещё короче")
    let stretch = Season.stretch
    Season.stretch = 1
    let fern = plantNamed("Папоротник", moisture: 1, dryingDays: 10)
    check(round2(fern.period), round2(10 / hot.pace()),
          "срок с погодой — через `period`")
    let yard = Garden(first: Seed.state)
    yard.rooms = [Room(name: "Балкон", plants: [fern]),
                  Room(name: "Спальня", plants: [fern])]
    yard.advance(to: Date().addingTimeInterval(86_400 / Garden.speed))
    check(yard.rooms[0].plants[0].moisture < yard.rooms[1].plants[0].moisture,
          "на балконе в жару сохнет быстрее, чем в спальне")
    Climate.settle(nil, on: true, now: now)
    check(Climate.stretch == 1 && Climate.boost == 1, "без погоды — как было")
    Season.stretch = stretch
}

print("сегодня на главной:")
do {
    check(Daypart.of(hour: 6) == .morning && Daypart.of(hour: 13) == .day
          && Daypart.of(hour: 18) == .evening && Daypart.of(hour: 23) == .night
          && Daypart.of(hour: 3) == .night,
          "утро с пяти, день с полудня, вечер с пяти, ночь с одиннадцати")
    check(Daypart.morning.greeting("Лера"), "Доброе утро, Лера",
          "приветствие по имени")
    check(Daypart.night.greeting("  "), "Доброй ночи",
          "не назвался — просто приветствие")
    check(Sky.sun(at: 13.5) == 0.5 && Sky.sun(at: 22) == nil
          && Sky.sun(at: 5.9) == nil,
          "солнце — с шести до девяти вечера, в полвторого — посередине")
    check(round2(Sky.height(0.5)), "1.00", "в середине дня — выше всего")
    let warm = Sky.glow(at: 6.5)
    let noon = Sky.glow(at: 13.5)
    check(warm.blue < noon.blue && Sky.glow(at: 23).blue > Sky.glow(at: 23).red,
          "утром свет тёплый, в полдень светлее, ночью синий")

    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC")!
    func at(_ day: Int) -> Date {
        utc.date(from: DateComponents(year: 2026, month: 3, day: day, hour: 12))!
    }
    let shelf = UserDefaults(suiteName: "sprout-today-check")!
    shelf.removePersistentDomain(forName: "sprout-today-check")
    let cabinet = Cabinet(store: shelf)
    let log = (1 ... 7).map { Watering(plant: "a", when: at($0), left: 0.3) }
    let trophies = Trophies.of(log, rooms: [], since: at(1), now: at(8),
                               calendar: utc)
    cabinet.review(trophies)
    let next = cabinet.next(trophies)
    check(next?.rank == Rank(.drops, 2) && next?.left == 3,
          "ближайшая медаль — «Десять поливов», осталось три")
    check(Cabinet(store: shelf).next(Trophies())?.rank == Rank(.feeder, 1),
          "ничего не набрано — та, где осталось меньше всего")
    shelf.removePersistentDomain(forName: "sprout-today-check")
}

print("уровень садовника и задания недели:")
do {
    check(Gardener.threshold(1) == 0 && Gardener.threshold(2) == 100
          && Gardener.threshold(3) == 300 && Gardener.threshold(5) == 1_000,
          "уровни: 0, 100, 300, 600, 1000 — каждый на сотню длиннее")
    check(Gardener.level(for: 99) == 1 && Gardener.level(for: 100) == 2
          && Gardener.level(for: 299) == 2 && Gardener.level(for: 300) == 3,
          "уровень — по порогу опыта")
    check(Gardener.title(1) == "Росток" && Gardener.title(12) == "Легенда сада"
          && Gardener.title(40) == "Легенда сада",
          "титулы с «Ростка»; после двенадцатого — «Легенда сада»")
    let three = [Watering(plant: "a", when: Date(), left: 0.3),
                 Watering(plant: "a", when: Date(), left: 0.5),
                 Watering(plant: "a", when: Date())]
    let me = Gardener.of(log: three, quests: 2, medals: 1)
    check(me.experience == 175,
          "три полива (один вовремя), два задания и медаль — 175 опыта")
    check(me.level == 2 && me.into == 75 && me.span == 200 && me.left == 125,
          "второй уровень: 75 из 200")
    check(Gardener.of(log: [], quests: 0, medals: 0).glasshouse.pots == 1
          && Gardener(experience: 100_000).glasshouse.pots == 8,
          "в оранжерее горшок на уровень, не больше восьми")
    let grown = Gardener(experience: Gardener.threshold(10))
    check(grown.glasshouse.blooms && grown.glasshouse.lights
          && grown.glasshouse.butterflies > 0
          && !Gardener(experience: 0).glasshouse.blooms,
          "с уровнем в оранжерее цветы, бабочки и гирлянда")

    let stretch = Season.stretch
    Season.stretch = 1
    defer { Season.stretch = stretch }
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC")!
    utc.firstWeekday = 2
    func at(_ day: Int, _ hour: Int, month: Int = 3) -> Date {
        utc.date(from: DateComponents(year: 2026, month: month, day: day,
                                      hour: hour))!
    }
    let weekly = Plant.new(name: "Неделька", species: "Фикус", dryingDays: 7,
                           id: "w")
    check(abs(Week.need([Room(name: "Зал", plants: [weekly])]) - 1) < 0.001,
          "недельному растению в настоящем времени нужен один полив в неделю")
    let ten = (0 ..< 10).map {
        Plant.new(name: "Р\($0)", species: "Фикус", dryingDays: 7, id: "r\($0)")
    }
    let hall = [Room(name: "Зал", plants: ten)]
    check(Week.goal(.onTime, need: 30) == 12 && Week.goal(.days, need: 30) == 5
          && Week.goal(.morning, need: 30) == 5,
          "цели большого сада — с потолком")
    check(Week.goal(.onTime, need: 0.5) == 1 && Week.goal(.days, need: 3) == 2,
          "у маленького сада цели маленькие, но не ноль")
    check((0 ..< 60).allSatisfy { Set(Week.quests(for: $0)).count == 3 }
          && Week.quests(for: 7) != Week.quests(for: 8)
          && Week.quests(for: -3).count == 3,
          "три разных задания, соседние недели не совпадают")

    // Неделя со 2 марта 2026, понедельник.
    let log = [
        Watering(plant: "r0", when: at(2, 8), left: 0.3),
        Watering(plant: "r1", when: at(2, 9), left: 0.25),
        Watering(plant: "r2", when: at(4, 20), left: 0.35),
        Watering(plant: "r3", when: at(6, 7), left: 0.1),
        Watering(plant: "r4", when: at(1, 9), left: 0.3),
        Watering(plant: "r5", when: at(9, 9), left: 0.3),
    ]
    let inside = log.filter { $0.when >= at(2, 0) && $0.when < at(9, 0) }
    func tally(_ quest: Quest, _ entries: [Watering] = inside,
               parched: Bool = false) -> Challenge {
        Week.challenge(quest, need: 30, entries: entries, parched: parched,
                       calendar: utc)
    }
    check(tally(.onTime).count == 3, "вовремя — три полива из четырёх")
    check(tally(.days).count == 3, "поливы в три разных дня")
    check(tally(.morning).count == 3, "утренние — в восемь, девять и семь")
    check(!tally(.noDrought).failed && tally(.noDrought).count == 4,
          "досуха не поливали — задание идёт")
    check(tally(.noDrought, parched: true).failed
          && tally(.noDrought, inside + [Watering(plant: "r6", when: at(5, 12),
                                                  left: 0)]).failed,
          "сухое растение или полив досуха — засуха срывает задание")
    check(tally(.noFlood, inside + [Watering(plant: "r7", when: at(5, 12),
                                             left: 0.7)]).failed,
          "полив по мокрой земле срывает задание")
    let full = Challenge(quest: .days, goal: 3, count: 3)
    check(full.done && full.progress == 1
          && !Challenge(quest: .noFlood, goal: 1, count: 5, failed: true).done,
          "набрано — сделано; сорвано — не сделано")
    let week = Week.of(at(4, 12), log: log, rooms: hall, now: at(4, 12),
                       calendar: utc)
    check(week.start == at(2, 0) && week.end == at(9, 0),
          "неделя — с понедельника до понедельника")
    check(week.key == "2026-W10" && week.challenges.count == 3,
          "десятая неделя, три задания")
    check(Week.of(at(4, 12), log: log, rooms: [], calendar: utc)
            .challenges.isEmpty
          && !Week.of(at(4, 12), log: log, rooms: [], calendar: utc).complete,
          "пустой сад — заданий нет, и выполненной неделя не считается")

    var north = Calendar(identifier: .gregorian)
    north.timeZone = TimeZone(identifier: "UTC")!
    func day(_ year: Int, _ month: Int) -> Date {
        north.date(from: DateComponents(year: year, month: month, day: 15))!
    }
    check(Season.stamp(day(2026, 12), side: .north, calendar: north)
            == "2027-winter"
          && Season.stamp(day(2027, 2), side: .north, calendar: north)
            == "2027-winter"
          && Season.stamp(day(2026, 4), side: .north, calendar: north)
            == "2026-spring",
          "декабрь — зима следующего года, вместе с январём и февралём")
    check(Season.stamp(day(2026, 7), side: .south, calendar: north)
            == "2026-winter"
          && Season.stamp(day(2026, 12), side: .south, calendar: north)
            == "2027-summer"
          && Season.stamp(day(2026, 7), side: .tropics, calendar: north)
            == "2026-summer",
          "на юге июль — зима, декабрь — лето; у экватора — как на севере")

    // Книга заданий: четыре полные недели весной — медаль весны.
    let suite = "sprout-quests-check"
    let shelf = UserDefaults(suiteName: suite)!
    shelf.removePersistentDomain(forName: suite)
    defer { shelf.removePersistentDomain(forName: suite) }
    let cabinet = Cabinet(store: shelf)
    let book = QuestBook(store: shelf)
    func done(_ key: String, _ count: Int) -> Week {
        let goals = Quest.allCases.prefix(3).map {
            Challenge(quest: $0, goal: 1, count: 1)
        }
        let open = goals.enumerated().map { index, challenge in
            index < count ? challenge
                : Challenge(quest: challenge.quest, goal: 2, count: 1)
        }
        return Week(start: Date(), end: Date(), key: key, challenges: open)
    }
    book.review(done("2026-W10", 2), season: "2026-spring", quarter: .spring,
                cabinet: cabinet)
    check(book.done == 2 && book.full == 0, "два задания недели из трёх")
    book.review(done("2026-W10", 1), season: "2026-spring", quarter: .spring,
                cabinet: cabinet)
    check(book.done == 2, "отменили полив — сделанное не отнимается")
    for number in 10 ... 12 {
        book.review(done("2026-W\(number)", 3), season: "2026-spring",
                    quarter: .spring, cabinet: cabinet)
    }
    book.review(done("2026-W12", 3), season: "2026-spring", quarter: .spring,
                cabinet: cabinet)
    check(book.full == 3 && book.seasons["2026-spring"] == 3
          && cabinet.level(.spring) == 0,
          "три полные недели — медали весны ещё нет")
    book.review(done("2026-W13", 3), season: "2026-spring", quarter: .spring,
                cabinet: cabinet)
    check(cabinet.level(.spring) == 1
          && cabinet.fresh.contains(Rank(.spring, 1)),
          "четвёртая полная неделя весны — медаль «Весенний садовник»")
    check(QuestBook(store: shelf).done == 12,
          "книга заданий переживает перезапуск")
    check(cabinet.next(Trophies()).map { !$0.rank.award.seasonal } ?? true,
          "медаль сезона не зовётся «ближайшей» — до неё год")
    book.review(level: 3)
    check(book.fresh == nil && book.celebrated == 3,
          "первый раз уровень запоминается молча")
    book.review(level: 3)
    book.review(level: 4)
    check(book.fresh == 4, "вырос — праздник")
    book.shown()
    check(book.fresh == nil, "показан — больше не ждёт")
    check(Lang.format("Полейте вовремя %lld раз", 3) == "Полейте вовремя 3 раза"
          && Lang.format("Поливайте %lld дней за неделю", 5)
            == "Поливайте 5 дней за неделю"
          && Lang.format("%lld поливов — и ни одного досуха", 1)
            == "1 полив — и ни одного досуха",
          "задания — с формами числа")
}

print("итоги года:")
do {
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC")!
    func at(_ month: Int, _ day: Int, _ hour: Int, year: Int = 2026) -> Date {
        utc.date(from: DateComponents(year: year, month: month, day: day,
                                      hour: hour))!
    }
    let baksik = Plant.new(name: "Баксик", species: "Монстера", dryingDays: 7,
                           id: "a", on: at(1, 5, 12), calendar: utc)
    let lera = Plant.new(name: "Лера", species: "Фикус", dryingDays: 7,
                         id: "b", on: at(2, 1, 12), calendar: utc)
    let kesha = Plant.new(name: "Кеша", species: "Кактус", dryingDays: 20,
                          id: "c", on: at(3, 1, 12), calendar: utc)
    let old = Plant.new(name: "Дед", species: "Фикус", dryingDays: 9,
                        id: "d", on: at(6, 1, 12, year: 2025), calendar: utc)
    let rooms = [Room(name: "Зал", plants: [baksik, lera, kesha, old])]
    var log = [Watering(plant: "a", when: at(12, 31, 8, year: 2025), left: 0.3)]
    log += (10 ... 14).map { Watering(plant: "a", when: at(1, $0, 8), left: 0.3) }
    log += [
        Watering(plant: "b", when: at(3, 3, 8), left: 0.5),
        Watering(plant: "b", when: at(3, 4, 8), left: 0.5),
        Watering(plant: "c", when: at(3, 5, 21), left: 0.1),
        Watering(plant: "a", when: at(3, 6, 8), left: 0.3),
        Watering(plant: "x", when: at(3, 7, 13)),
    ]
    // Полив по влажной земле в итоги не идёт.
    log.append(Watering(plant: "a", when: at(3, 8, 8), left: 0.8))
    let recap = Recap.of(log, rooms: rooms,
                         awards: [Rank(.drops, 1): at(1, 10, 8),
                                  Rank(.streak, 2): at(12, 31, 8, year: 2025)],
                         year: 2026, now: at(9, 25, 12), calendar: utc)
    check("\(recap.waterings)", "10",
          "поливы года — без прошлогоднего и без полива по влажной земле")
    check(Recap.needed(Watering(plant: "a", when: at(3, 8, 8)))
          && !Recap.needed(Watering(plant: "a", when: at(3, 8, 8), left: 0.6))
          && Recap.needed(Watering(plant: "a", when: at(3, 8, 8), left: 0.59)),
          "нужный полив — не по влажной земле; без остатка — нужный")
    let early = [Watering(plant: "a", when: at(1, 2, 8))]
    check(Recap.place(early, now: at(12, 1, 9), calendar: utc) == .banner
          && Recap.place([], now: at(1, 15, 20), calendar: utc) == .banner,
          "итоги баннером — с 1 декабря по 15 января")
    check(Recap.place(early, now: at(1, 16, 9), calendar: utc) == .hidden,
          "16 января и две недели журнала — итогов нет")
    check(Recap.place(early, now: at(4, 2, 9), calendar: utc) == .footer
          && Recap.place(early, now: at(3, 31, 9), calendar: utc) == .hidden,
          "вне сезона — внизу, с девяноста дней журнала")
    check(Recap.year(for: at(1, 10, 9), calendar: utc) == 2025
          && Recap.year(for: at(12, 10, 9), calendar: utc) == 2026,
          "в январе итоги — за прошедший год")
    check("\(recap.days)", "10", "десять дней с поливом")
    check("\(recap.streak)", "5", "самая длинная череда за год — пять дней")
    check(recap.favorite?.name ?? "—", "Баксик", "любимчик — кого поливали чаще")
    check("\(recap.favorite?.count ?? 0)", "6", "шесть поливов любимчика")
    check(recap.podium.map(\.name) == ["Баксик", "Лера", "Кеша"],
          "пьедестал — по числу поливов; ушедшего растения нет")
    check("\(recap.peakHour ?? -1)", "8", "чаще всего — в восемь утра")
    check(recap.persona == .lark, "восемь утра — жаворонок")
    check(round2(recap.onTime ?? 0), "0.67",
          "вовремя — шесть из девяти, где известен остаток")
    check("\(recap.bestMonth ?? -1)", "0", "поровну — первый из лучших месяцев")
    check("\(recap.added)", "3", "добавлены в этом году — трое")
    check("\(recap.plants)", "4", "в саду — четверо")
    check(recap.awards == [Rank(.drops, 1)], "награды года — без прошлогодних")
    check(recap.lit.contains(9) && !recap.lit.contains(8),
          "десятое января — десятый день года")
    check("\(recap.length)", "365", "2026 — не високосный")
    check("\(recap.passed)", "268",
          "по 25 сентября прошло 268 дней года — остальные впереди")
    let lastYear = Recap.of([], rooms: rooms, awards: [:], year: 2025,
                            now: at(9, 25, 12), calendar: utc)
    check("\(lastYear.passed)", "365", "прошлый год прошёл целиком")
    check(recap.deck == [.intro, .waterings, .favorite, .podium, .streak,
                         .rhythm, .aim, .months, .garden, .awards, .outro],
          "все слайды, когда есть о чём рассказать")
    let blank = Recap.of([], rooms: rooms, awards: [:], year: 2026,
                         now: at(9, 25, 12), calendar: utc)
    check(blank.deck == [.intro, .garden, .outro],
          "пустой год — вступление, сад и прощание")
    check(Recap.Persona(hour: 23) == .owl && Recap.Persona(hour: 2) == .owl,
          "ночью — сова")
    check(Recap.Persona(hour: 13) == .day && Recap.Persona(hour: 19) == .evening,
          "днём — дневной, вечером — вечерний")
    let notes = recap.melody()
    check("\(notes.count)", "26", "такт на месяц: два полных и десять по ноте")
    check(notes.allSatisfy { $0.at >= 0 && $0.at < Recap.length() },
          "все ноты — внутри мелодии")
    check(notes.allSatisfy { $0.pitch >= 220 && $0.pitch < 1_800 },
          "ноты — в мягком регистре шкатулки")
    let sound = Spheres.render(notes, seconds: Recap.length())
    let loud = sound.map { abs($0) }.max() ?? 0
    check(loud > 0.05 && loud <= 1, "мелодия звучит и не хрипит")
    check("\(sound.count)",
          "\(Int((Recap.length() + Spheres.tail) * Double(Spheres.rate)) * 2)",
          "длина — такты и хвост зала, стерео")
}

print("метки на горшках:")
do {
    let id = "4F1C2A9E-0B7D-4E21-9C3A-5D6E7F809A1B"
    let link = PotTag.link(id)
    check(link?.absoluteString ?? "", "sprout://plant/" + id, "ссылка на растение")
    check(link.flatMap(PotTag.plant(in:)) == id, "ссылка читается обратно")
    check(PotTag.link("baksik").flatMap(PotTag.plant(in:)) == "baksik",
          "номер макета — тоже")
    check(PotTag.plant(in: URL(string: "SPROUT://Plant/baksik")!) == "baksik",
          "схема и хост без учёта регистра")
    check(PotTag.link("") == nil, "пустой номер не пишется")
    check(PotTag.link("Баксик") == nil, "кириллица в номере не пишется")
    check(PotTag.link("a/b") == nil, "косая черта в номере не пишется")
    check(PotTag.link(String(repeating: "a", count: 65)) == nil,
          "слишком длинный номер не пишется")
    for foreign in ["https://example.com/plant/baksik", "sprout://room/baksik",
                    "sprout://plant/", "sprout://plant/a/b",
                    "sprout://plant/baksik?x=1", "sprout://plant/baksik#top",
                    "sprout://plant/%D0%91"] {
        check(PotTag.plant(in: URL(string: foreign)!) == nil,
              "чужая ссылка: \(foreign)")
    }

    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let rooms = [Room(name: "Кухня",
                      plants: [plantNamed("baksik", moisture: 0.3, dryingDays: 7)])]
    let url = PotTag.link("baksik")
    check(PotTag.react(to: url, rooms: rooms, log: [], mode: .now, now: now)
          == .water("baksik"), "сразу — полить")
    check(PotTag.react(to: url, rooms: rooms, log: [], mode: .ask, now: now)
          == .ask("baksik"), "спросить — спросить")
    check(PotTag.react(to: PotTag.link("boris"), rooms: rooms, log: [],
                       mode: .now, now: now) == .gone,
          "растения в саду нет — так и сказать")
    check(PotTag.react(to: nil, rooms: rooms, log: [], mode: .now, now: now)
          == .foreign, "пустая метка — чужая")
    let recent = [Watering(plant: "baksik", when: now.addingTimeInterval(-300))]
    check(PotTag.react(to: url, rooms: rooms, log: recent, mode: .now, now: now)
          == .fresh("baksik", now.addingTimeInterval(-300)),
          "полит пять минут назад — второй раз не поливаем")
    let older = [Watering(plant: "baksik", when: now.addingTimeInterval(-700))]
    check(PotTag.react(to: url, rooms: rooms, log: older, mode: .now, now: now)
          == .water("baksik"), "двенадцать минут назад — уже можно")
    let other = [Watering(plant: "boris", when: now.addingTimeInterval(-60))]
    check(PotTag.lately("baksik", log: other, now: now) == nil,
          "чужой полив не считается")
    let ahead = [Watering(plant: "baksik", when: now.addingTimeInterval(600))]
    check(PotTag.lately("baksik", log: ahead, now: now) != nil,
          "полив из будущего — свежий")
}

print("открытка растения:")
do {
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC")!
    let march = utc.date(from: DateComponents(year: 2024, month: 3, day: 1,
                                              hour: 9))!
    check(Postcard.days(since: DateComponents(year: 2024, month: 1, day: 1),
                        to: march, calendar: utc) == 60,
          "с 1 января по 1 марта високосного — 60 дней")
    check(Postcard.days(since: DateComponents(year: 2024, month: 3, day: 1),
                        to: march, calendar: utc) == 0, "добавлен сегодня — ноль")
    check(Postcard.days(since: DateComponents(year: 2025, month: 1, day: 1),
                        to: march, calendar: utc) == 0, "дата в будущем — ноль")
    check(Postcard.days(since: DateComponents(), to: march, calendar: utc) == 0,
          "без даты — ноль")
    check(Postcard.age(0), "Первый день", "в первый день")
    check(Postcard.age(1), "1 день", "один день")
    check(Postcard.age(3), "3 дня", "три дня")
    check(Postcard.age(60), "60 дней", "шестьдесят дней")
    check(Postcard.streak(1) == nil, "один день подряд — не серия")
    check(Postcard.streak(5) == 5, "пять дней подряд — серия")
    check(Postcard.width * Postcard.scale == 1080
          && Postcard.height * Postcard.scale == 1350, "картинка 1080 × 1350")
}

print("другие языки:")
do {
    defer { language = "ru" }
    language = "en"
    check(Lang.format("%lld растений", 1), "1 plant", "английский: одно")
    check(Lang.format("%lld растений", 5), "5 plants", "английский: много")
    check(Lang.format("%lld дней", 2), "2 days", "английский: дни")
    check(Species.periodLabel(1), "Every 1 day", "английский: барабан")
    check(Bench.preparing(0.5), "Preparing model: 50%",
          "английский: модель готовится")
    language = "pl"
    check(Lang.format("%lld растений", 2), "2 rośliny", "польский: few")
    check(Lang.format("%lld растений", 5), "5 roślin", "польский: many")
    check(Lang.format("%lld растений", 22), "22 rośliny", "польский: 22")
    language = "cs"
    check(Lang.format("%lld растений", 3), "3 rostliny", "чешский: few")
    check(Lang.format("%lld растений", 7), "7 rostlin", "чешский: other")
    language = "ar"
    check(Lang.format("%lld растений", 2), "2 نبتتان", "арабский: два")
    check(Lang.format("%lld растений", 7), "7 نبتات", "арабский: few")
    check(Lang.format("%lld растений", 11), "11 نبتة", "арабский: many")
    language = "ja"
    check(Lang.format("%lld растений", 3), "3株", "японский: одна форма")
    language = "tr"
    check(Lang.format("%lld%%", 50), "%50", "турецкий: знак процента впереди")
    language = "de"
    check(Lang.format("%lld%%", 50), "50\u{00A0}%", "немецкий: неразрывный пробел")
    language = "fr"
    check(Seed.dueLine([]), "Aucune plante à arroser aujourd’hui.",
          "французский: Siri")
}

// Лента комнат растёт до заголовка без отката: ширина имени по ходу
// прокрутки только растёт (или только ужимается) и не заезжает под кнопки.
// Числа — iPhone 17 Pro: 402 пункта, четыре кнопки справа.
do {
    let strip: CGFloat = 402, corner: CGFloat = 248
    func fits(_ grown: CGFloat) -> CGFloat {
        max(strip - Swell.trail(corner, grown: grown) - 72, 40)
    }
    for natural: CGFloat in [105, 165, 400] {
        var last = Swell.width(natural: natural, rest: 22.0 / 34, grown: 0,
                               fits: fits)
        let rising = Swell.width(natural: natural, rest: 22.0 / 34, grown: 1,
                                 fits: fits) >= last
        var steady = true, inside = true
        for step in 1 ... 100 {
            let grown = CGFloat(step) / 100
            let now = Swell.width(natural: natural, rest: 22.0 / 34,
                                  grown: grown, fits: fits)
            if rising ? now < last - 0.0001 : now > last + 0.0001 {
                steady = false
            }
            if now > fits(grown) + 0.0001 { inside = false }
            last = now
        }
        check(steady, "лента: имя шириной \(Int(natural)) идёт в одну сторону")
        check(inside, "лента: имя шириной \(Int(natural)) не под кнопками")
    }
    check(round2(Double(Swell.width(natural: 105, rest: 22.0 / 34, grown: 0,
                                    fits: fits))), "67.94",
          "лента: в покое — кегль покоя")
    check(round2(Double(Swell.width(natural: 105, rest: 22.0 / 34, grown: 1,
                                    fits: fits))), "82.00",
          "лента: доросшее — не шире места у кнопок")
}

print("единый движок статусов:")
do {
    let kept = (Season.stretch, Climate.stretch)
    Season.stretch = 1
    Climate.stretch = 1
    defer {
        Season.stretch = kept.0
        Climate.stretch = kept.1
    }
    check(MoistureStatus(moisture: 0.14) == .urgent, "14 % — сухо")
    check(MoistureStatus(moisture: 0.25) == .soon, "25 % — скоро пить")
    check(MoistureStatus(moisture: 0.45) == .ok, "45 % — норма")
    check(MoistureStatus(moisture: 0.89) == .wet, "89 % — влажно")
    check(MoistureStatus(moisture: 0.6) == .wet
          && MoistureStatus(moisture: 0.59) == .ok
          && MoistureStatus(moisture: 0.4) == .ok
          && MoistureStatus(moisture: 0.39) == .soon
          && MoistureStatus(moisture: 0.2) == .soon
          && MoistureStatus(moisture: 0.19) == .urgent,
          "пороги 60 / 40 / 20 — включительно сверху")
    check(MoistureStatus(moisture: nil) == .unknown, "числа нет — проверьте землю")
    check(MoistureStatus(moisture: 0.65, wetFrom: 0.7) == .ok,
          "порог «влажно» у вида может быть свой")
    let dry = plant(moisture: 0.14, dryingDays: 7)
    check(dry.nextWateringText, "Полить сегодня", "14 % при недельном — «Полить сегодня»")
    check(dry.status.word, "Сухо — полить сегодня", "и слово статуса")
    // 14 % × 7 суток ≈ 1 день — раньше выходило «завтра».
    check(dry.daysUntilWatering == 1 && dry.needsWaterToday,
          "срок «1 день», но сухое — в «полить сегодня»")
    var never = true
    for step in 0 ..< 200 {
        let m = Double(step) / 1_000
        for days in [1.0, 2, 5, 7, 9, 14, 30, 57, 90] {
            let text = MoistureStatus.nextWatering(moisture: m, period: days,
                                                   estimated: true)
            if text.contains("завтра") { never = false }
        }
    }
    check(never, "сухому «завтра» не скажется ни при каком сроке")
    check(plant(moisture: 0.25, dryingDays: 6).nextWateringText,
          "Скоро: примерно через 2 дня", "25 % при шестидневном — скоро, примерно")
    check(plant(moisture: 0.3, dryingDays: 3).nextWateringText,
          "Скоро: примерно завтра", "скоро и завтра — можно")
    check(MoistureStatus.nextWatering(moisture: 0.3, period: 10,
                                      estimated: false),
          "Скоро: через 3 дня", "по датчику — без «примерно»")
    check(plant(moisture: 0.45, dryingDays: 12).nextWateringText,
          "Полив примерно через 5 дней", "норма — «Полив через»")
    check(plant(moisture: 0.24, dryingDays: 2).needsWaterToday,
          "у двухдневного 24 % — ноль дней, тоже сегодня")
    check(plant(moisture: 0.89).wateringGuard == .warn(0.89)
          && plant(moisture: 0.6).wateringGuard == .warn(0.6)
          && plant(moisture: 0.59).wateringGuard == .allow
          && plant(moisture: 0.14).wateringGuard == .allow,
          "защита от перелива — с порога «влажно»")
    check(MoistureStatus.wet.symbol == "drop.fill"
          && MoistureStatus.ok.symbol == "checkmark.circle.fill"
          && MoistureStatus.soon.symbol == "clock.fill"
          && MoistureStatus.urgent.symbol == "exclamationmark.triangle.fill"
          && MoistureStatus.unknown.symbol == "questionmark.circle",
          "значки статусов")
    check(MoistureStatus.allCases.map(\.word) == [
        "Влажно — не поливать", "Норма", "Скоро пить",
        "Сухо — полить сегодня", "Проверьте землю"], "слова статусов")
    check(MoistureStatus.allCases.map(\.tone)
          == [.water, .green, .warn, .alarm, .secondary], "цвета — токенами")

    // Один набор: карточка дня, обход, напоминание, статистика, часы.
    let rooms = [
        Room(name: "Спальня", plants: [
            plantNamed("Сухой", moisture: 0.14, dryingDays: 7),
            plantNamed("Скоро", moisture: 0.3, dryingDays: 10),
            plantNamed("Влажный", moisture: 0.89, dryingDays: 9),
        ]),
        Room(name: "Кухня", plants: [
            plantNamed("Короткий", moisture: 0.24, dryingDays: 2),
            plantNamed("Норма", moisture: 0.5, dryingDays: 8),
        ]),
    ]
    let today = MoistureStatus.needsWater(in: rooms).map(\.id)
    check(today == ["Сухой", "Короткий"], "полить сегодня — сухой и с нулём дней")
    check(Round.stops(in: rooms).map(\.id) == today, "обход — тот же набор")
    let due = Reminder.next(in: rooms)
    check(due.map { Set($0.ids) } == Set(today) && due?.after == Reminder.soonest,
          "напоминание будит тот же набор — сразу")
    check(Almanac.now(rooms).alarm == today.count, "«Ждут воды» в статистике — тот же")
    check(Wrist.of(rooms).thirsty.map(\.id).sorted() == today.sorted(),
          "часы — тот же")
    check(Seed.dueLine(MoistureStatus.needsWater(in: rooms)),
          "Сегодня ждут воды Сухой и Короткий.", "строка Siri — тот же")
    let line = MoistureStatus.dayLine(room: rooms[0], in: rooms)
    check(line == "Сегодня ждёт воды Сухой.", "приветствие называет сухого")
    let calm = Room(name: "Зал", plants: [
        plantNamed("Ок", moisture: 0.9, dryingDays: 9),
    ])
    let elsewhere = MoistureStatus.dayLine(room: calm, in: rooms + [calm])
    check(!elsewhere.contains("довольны") && elsewhere.contains("2"),
          "здесь пить некому, а в саду есть — «все довольны» не скажется")
    check(MoistureStatus.dayLine(room: calm, in: [calm])
          == "Здесь все довольны — можно выдохнуть.",
          "довольны — только когда в саду пить некому")
    let overview = Sage.overview(rooms)
    check(!overview.contains("Needs water today: nobody")
          && overview.contains("\"Сухой\""),
          "«Спросить сад» с растением на 14 % не скажет «никого»")
}

print("склонения по числу:")
do {
    // Формы — по CLDR, тем же выбором, что у каталога (`Catalog.form`).
    let numbers = [0, 1, 2, 4, 5, 11, 12, 21, 22, 25, 101]
    let forms = ["many", "one", "few", "few", "many", "many", "many", "one",
                 "few", "many", "one"]
    check(numbers.map { Catalog.form("ru", $0) } == forms,
          "русские формы: 0, 1, 2, 4, 5, 11, 12, 21, 22, 25, 101")
    func row(_ key: String, _ one: String, _ few: String,
             _ many: String) -> [String] {
        numbers.map { n in
            let word = ["one": one, "few": few, "many": many][Catalog.form("ru", n)]!
            return key.replacingOccurrences(of: "%lld", with: "\(n)")
                .replacingOccurrences(of: "{w}", with: word)
        }
    }
    let words: [(String, String, String, String, String)] = [
        ("%lld растений", "%lld {w}", "растение", "растения", "растений"),
        ("%lld дней", "%lld {w}", "день", "дня", "дней"),
        ("Раз в %lld месяцев", "Раз в %lld {w}", "месяц", "месяца", "месяцев"),
        ("%lld поливов", "%lld {w}", "полив", "полива", "поливов"),
        ("раз в %lld минут", "раз в %lld {w}", "минуту", "минуты", "минут"),
        ("Полив через %lld дней", "Полив через %lld {w}", "день", "дня", "дней"),
    ]
    for (key, shape, one, few, many) in words {
        let got = numbers.map { Lang.format(key, $0) }
        check(got == row(shape, one, few, many),
              "«\(one)»: \(got.joined(separator: ", "))")
    }
    // Комнат с числом на экране нет («комнат: 3» — после двоеточия), ключа
    // в каталоге нет; формы слова — тем же выбором.
    let rooms = numbers.map { n in
        "\(n) " + ["one": "комната", "few": "комнаты",
                    "many": "комнат"][Catalog.form("ru", n)]!
    }
    check(rooms == ["0 комнат", "1 комната", "2 комнаты", "4 комнаты",
                    "5 комнат", "11 комнат", "12 комнат", "21 комната",
                    "22 комнаты", "25 комнат", "101 комната"],
          "«комната» — те же формы CLDR")
}

print("единый источник чисел:")
do {
    check(Seed.blank.rooms.isEmpty && Seed.blank.log.isEmpty,
          "первый запуск — пустой сад, без примера")
    let yard = Garden(first: Seed.state)
    let kept = (yard.rooms, yard.log)
    yard.rooms = [Room(name: "Моя", plants: [])]
    yard.showSample()
    check(yard.plantCount == Seed.rooms.flatMap(\.plants).count
          && yard.rooms.contains { $0.name == "Моя" },
          "«Показать пример» — растения примера, своя пустая комната осталась")
    let before = yard.rooms
    yard.showSample()
    check(yard.rooms == before, "второй раз пример сад не трогает")
    yard.rooms = kept.0
    yard.save()
    // Сады в 0, 18 и 100 растений: группы «Сад сегодня» = растений сада =
    // число в профиле (`Garden.plantCount`).
    for size in [0, 18, 100] {
        let plants = (0 ..< size).map { index in
            plantNamed("Р\(index)", moisture: Double(index % 21) / 20,
                       dryingDays: [1.5, 2, 5, 7, 14, 57][index % 6])
        }
        let rooms = stride(from: 0, to: max(size, 1), by: 7).map { start in
            Room(name: "Комната \(start)",
                 plants: Array(plants[min(start, size) ..< min(start + 7, size)]))
        }
        let garden = Garden(first: Seed.state)
        let saved = garden.rooms
        garden.rooms = rooms
        let now = Almanac.now(garden.rooms)
        check(now.calm + now.warn + now.alarm == size
              && now.count == garden.plantCount && garden.plantCount == size
              && now.levels.count == size,
              "\(size) растений: группы \(now.calm)+\(now.warn)+\(now.alarm) "
              + "= в саду = в профиле")
        check(now.alarm == MoistureStatus.needsWater(in: rooms).count
              && now.warn == plants.filter {
                  !$0.needsWaterToday && $0.status == .soon
              }.count,
              "\(size) растений: «Ждут воды» — тот же набор, что на карточке дня")
        garden.rooms = saved
    }
}

print("источник влажности:")
do {
    let kept = (Season.stretch, Climate.stretch)
    Season.stretch = 1
    Climate.stretch = 1
    defer {
        Season.stretch = kept.0
        Climate.stretch = kept.1
    }
    // Старый файл: поля source нет — читается, влажность посчитанная.
    let old = try! JSONEncoder().encode(plant(moisture: 0.5))
    var json = try! JSONSerialization.jsonObject(with: old) as! [String: Any]
    json.removeValue(forKey: "source")
    let decoded = try? JSONDecoder().decode(
        Plant.self, from: JSONSerialization.data(withJSONObject: json))
    check(decoded?.source == nil && decoded?.estimated == true,
          "растение прежней сборки читается — расчёт")
    var sensed = plant(moisture: 0.5, dryingDays: 5)
    sensed.sensor = Sensor(kind: .flora, id: "s", name: "Flower care")
    sensed.sensor?.last = Reading(moisture: 30, battery: 82, when: Date())
    sensed.source = .sensor
    let back = try? JSONDecoder().decode(Plant.self,
                                         from: JSONEncoder().encode(sensed))
    check(back?.source == .sensor, "источник переживает запись")
    check(!sensed.estimated && sensed.moistureLabel == "50%"
          && sensed.sourceLabel == "Датчик",
          "с датчика — без «≈», плашка «Датчик»")
    check(sensed.moistureLine, "Влажность 50% · Датчик · батарейка 82%",
          "одна строка влажности: без сырого процента датчика")
    var dried = sensed
    dried.dry(days: 2)
    check(dried.moisture == 0.5, "с датчика между показаниями не сохнет")
    check(Reminder.delay(for: sensed) == nil,
          "с датчика срок напоминания скажет новое показание")
    check(sensed.nextWateringText == "Полив через 3 дня",
          "срок по датчику — без «примерно»")
    var guessed = plant(moisture: 0.5, dryingDays: 5)
    guessed.dry(days: 1)
    check(round2(guessed.moisture) == "0.30" && guessed.estimated
          && guessed.moistureLabel == "≈30%"
          && guessed.moistureLine == "Влажность ≈30% · Расчёт",
          "посчитанное сохнет и показывается «≈» с «Расчёт»")
    check(guessed.nextWateringText.contains("примерно"), "срок — «примерно»")
    // Полив рукой: до нового показания — расчёт.
    let yard = Garden(first: Seed.state)
    let saved = yard.rooms
    yard.rooms = [Room(name: "Тест", plants: [sensed])]
    yard.water("x", anyway: true)
    check(yard.plant(id: "x")?.estimated == true, "полили рукой — расчёт")
    _ = yard.sense("x", Reading(moisture: 40, when: Date()))
    check(yard.plant(id: "x")?.source == .sensor
          && yard.plant(id: "x")?.estimated == false,
          "новое показание — снова датчик")
    yard.link("x", sensor: nil)
    check(yard.plant(id: "x")?.estimated == true, "отвязали датчик — расчёт")
    yard.rooms = saved
    yard.save()

    // «Последний полив» при посадке.
    check(Start.moisture(last: .today, soil: nil, period: 7) == 1, "сегодня — 100 %")
    check(round2(Start.moisture(last: .yesterday, soil: nil, period: 7)!) == "0.86",
          "вчера — на сутки меньше")
    check(round2(Start.moisture(last: .longAgo, soil: nil, period: 7)!) == "0.57",
          "три дня назад — на трое суток меньше")
    check(Start.moisture(last: .longAgo, soil: nil, period: 2) == 0,
          "у двухдневного три дня назад — сухо")
    check(Start.moisture(last: .unknown, soil: nil, period: 7) == nil
          && MoistureStatus(moisture: Start.moisture(last: .unknown, soil: nil,
                                                    period: 7)) == .unknown,
          "не помню и землю не трогали — «Проверьте землю»")
    check(MoistureStatus(moisture: Start.moisture(last: .unknown, soil: .dry,
                                                 period: 7)) == .urgent
          && MoistureStatus(moisture: Start.moisture(last: .unknown, soil: .damp,
                                                    period: 7)) == .soon
          && MoistureStatus(moisture: Start.moisture(last: .unknown, soil: .wet,
                                                    period: 7)) == .wet,
          "сухая — сегодня, чуть влажная — скоро, мокрая — влажно")
    check(Start.Last.allCases.map(\.title)
          == ["Сегодня", "Вчера", "3+ дня назад", "Не помню"]
          && Start.Soil.allCases.map(\.title) == ["Сухая", "Чуть влажная", "Мокрая"],
          "ответы — словами экрана")
    let seedling = Plant.new(name: "Новый", species: "Фикус", dryingDays: 7,
                             moisture: Start.Soil.dry.moisture)
    check(seedling.needsWaterToday && seedling.nextWateringText == "Полить сегодня",
          "сухое при посадке — «Полить сегодня»")
}

print("контраст цветов:")
do {
    // Каждый цвет со смыслом — на фоне и на карточке, в обеих темах.
    for (name, pair, role) in Legible.all {
        guard let floor = Legible.floor(role) else { continue }
        for dark in [false, true] {
            let got = Legible.worst(pair, role, dark: dark)
            check(got >= floor, "\(name) \(dark ? "тёмная" : "светлая"): "
                  + "\(round2(got)) от \(round2(floor))")
        }
    }
    let nights = [Legible.night, Legible.nightTrip]
    for (name, paint) in Legible.nightInks {
        let got = nights.map { paint.contrast(on: $0) }.min() ?? 1
        check(got >= 4.5, "\(name) на подложке живых действий: \(round2(got))")
    }
    // Мерка сама: белое на чёрном — 21, #777 на белом — известные 4.48.
    check(round2(Paint(hex: 0xFFFFFF).contrast(on: Paint(hex: 0))), "21.00",
          "контраст: белое на чёрном")
    check(round2(Paint(hex: 0x777777).contrast(on: Paint(hex: 0xFFFFFF))),
          "4.48", "контраст: #777 на белом")
    // Вторичный текст — не системные 60%: на белом их мало.
    check(Paint(60, 60, 67, 0.6).contrast(on: Legible.background.light) < 4.5,
          "контраст: системные 60% не проходят — потому свой вторичный")
}

print("защита от перелива:")
do {
    let yard = Garden(first: Seed.state)
    let kept = yard.state
    let start = GardenState(owner: "", rooms: [Room(name: "Т", plants: [
        plantNamed("Мокрый", moisture: 0.89, dryingDays: 7),
        plantNamed("Сухой", moisture: 0.3, dryingDays: 7),
        plantNamed("Норма", moisture: 0.5, dryingDays: 7),
        plantNamed("Пустыня", moisture: 0.1, dryingDays: 7),
    ])], savedAt: Date())
    yard.restore(start)
    check(yard.wetCheck("Мокрый") == 0.89 && yard.wetCheck("Сухой") == nil
          && yard.wetCheck("Норма") == nil && yard.wetCheck("нет") == nil,
          "переспросить — только влажную землю")
    check(yard.water("Мокрый") == nil && yard.log.isEmpty
          && yard.plant(id: "Мокрый")?.moisture == 0.89,
          "89 % без подтверждения — записи нет, влажность та же")
    check(yard.water("Сухой") != nil && yard.log.count == 1
          && yard.log.last?.extra == nil
          && yard.plant(id: "Сухой")?.moisture == 1,
          "30 % — полито одним нажатием, без вопроса")
    check(yard.water("Мокрый", anyway: true) != nil && yard.log.count == 2
          && yard.log.last?.extra == true && yard.log.last?.counts == false,
          "подтвердили — полив записан лишним")
    check(Gardener.of(log: yard.log, quests: 0, medals: 0).experience
          == Gardener.pour + Gardener.aim,
          "лишний полив опыта не даёт, вовремя — даёт")
    let day = Calendar.current.startOfDay(for: Date())
    let extraOnly = [Watering(plant: "Мокрый", when: day.addingTimeInterval(3_600),
                              left: 0.9, extra: true)]
    check(Score.of(extraOnly, rooms: start.rooms).streak == 0,
          "день с одним лишним поливом в серию не идёт")
    check(Trophies.of(extraOnly, rooms: start.rooms, since: day).count(.drops) == 0,
          "лишний полив наград не приносит")
    let week = Week.of(Date(), log: extraOnly, rooms: start.rooms)
    check(week.challenges.allSatisfy { $0.count == 0 },
          "лишний полив в задания недели не идёт")
    // Массовый полив: только «скоро пить» и «сухо».
    yard.restore(start)
    let poured = yard.waterNeeded()
    check(Set(poured.map(\.plant)) == ["Сухой", "Пустыня"]
          && yard.plant(id: "Мокрый")?.moisture == 0.89
          && yard.plant(id: "Норма")?.moisture == 0.5 && yard.log.count == 2,
          "«Полить всех» — без влажных и тех, что в норме")
    yard.restore(start)
    check(yard.waterNeeded(["Мокрый", "Сухой", "Пустыня"]).map(\.plant) == ["Пустыня"],
          "массовый полив из списка — только ждущие воды (30 % с запасом дней не в счёт)")
    // «Полить всех» на главной: набор, счётчик и полив — одна функция.
    // Короткий срок: 35 % при сроке в один день — «ноль дней» (ждёт воды), но
    // статус «в норме»/«скоро». Мокрый с нулём дней — под защитой, не считается.
    var dueRooms = start.rooms
    dueRooms[0].plants.append(plantNamed("Суточный", moisture: 0.45, dryingDays: 1))
    var snoozedOne = plantNamed("Отложенный", moisture: 0.1, dryingDays: 7)
    snoozedOne.snoozed = Date().addingTimeInterval(3_600)
    dueRooms[0].plants.append(snoozedOne)
    let shown = MoistureStatus.pourable(in: dueRooms)
    let dueIds = Set(MoistureStatus.needsWater(in: dueRooms).map(\.id))
    check(dueIds.contains("Суточный") && !dueIds.contains("Отложенный"),
          "ждущие воды: суточный (ноль дней) да, отложенный нет")
    check(Set(shown.map(\.id)) == Set(dueRooms.flatMap(\.plants).filter {
        dueIds.contains($0.id) && $0.wateringGuard == .allow
    }.map(\.id)), "кнопка показывает needsWater без защищённых от перелива")
    var dueState = start
    dueState.rooms = dueRooms
    dueState.log = []
    yard.restore(dueState)
    let ids = shown.map(\.id)
    let done = yard.waterNeeded(ids)
    check(done.count == shown.count && Set(done.map(\.plant)) == Set(ids),
          "«Полить всех (n)» поливает ровно n показанных, не меньше")
    check(MoistureStatus.pourable(in: yard.rooms).isEmpty,
          "после полива кнопке некого — она скрывается, а не молчит")
    yard.restore(start)
    check(Set(yard.waterNeeded().map(\.plant)) == Set(poured.map(\.plant)),
          "без списка — по-прежнему «скоро пить» и «сухо» (отъезд)")
    // Старый журнал: поля нет — полив засчитывается.
    let old = try! JSONEncoder().encode(Watering(plant: "x", when: day))
    let back = try! JSONDecoder().decode(Watering.self, from: old)
    check(back.extra == nil && back.counts, "журнал прежних сборок читается, полив не лишний")
    let marked = try! JSONEncoder().encode(Watering(plant: "x", when: day, extra: true))
    check(try! JSONDecoder().decode(Watering.self, from: marked).extra == true,
          "отметка «лишний» доходит через файл и iCloud")
    // Часы: та же защита.
    var wrist = Wrist(pots: [
        Wrist.Pot(id: "м", name: "м", room: "к", moisture: 0.89, period: 7),
        Wrist.Pot(id: "с", name: "с", room: "к", moisture: 0.3, period: 7),
    ], sent: day)
    check(wrist.pots[0].wet && !wrist.pots[1].wet, "часы: влажный горшок узнают")
    check(!wrist.water("м") && wrist.pots.first { $0.id == "м" }?.moisture == 0.89,
          "часы: 89 % без подтверждения не поливают")
    check(wrist.water("с") && wrist.water("м", anyway: true),
          "часы: 30 % — сразу, 89 % — с подтверждением")
    yard.restore(kept)
}

print("честные серия и задания:")
do {
    let kept = (Season.stretch, Climate.stretch)
    Season.stretch = 1
    Climate.stretch = 1
    defer {
        Season.stretch = kept.0
        Climate.stretch = kept.1
    }
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC")!
    let start = utc.date(from: DateComponents(year: 2026, month: 3, day: 2))!
    func moment(_ day: Int, _ hour: Int) -> Date {
        start.addingTimeInterval(Double(day) * 86_400 + Double(hour) * 3_600)
    }
    let periods: [Double] = [1, 3, 7, 14]
    let initial: [Double] = [0.5, 0.3, 0.9, 0.2]
    /// 30 дней сада: каждое утро в девять — полить тех, кому пора
    /// (`daily == false`), или всех подряд, подтверждая влажных.
    func simulate(daily: Bool, skip: Set<Int> = [], fair: Date? = start)
        -> (score: Score, grower: Gardener, week: Week) {
        var levels = initial
        var at = start
        var log: [Watering] = []
        let names = periods.indices.map { "п\($0)" }
        func dry(to moment: Date) {
            let days = moment.timeIntervalSince(at) / 86_400
            for index in levels.indices {
                levels[index] = max(0, levels[index] - days / periods[index])
            }
            at = moment
        }
        for day in 0 ... 30 {
            dry(to: moment(day, 9))
            guard !skip.contains(day) else { continue }
            for index in levels.indices {
                let due = MoistureStatus.due(moisture: levels[index],
                                             period: periods[index])
                guard daily || due else { continue }
                let wet = MoistureStatus.wateringGuard(moisture: levels[index])
                    != .allow
                log.append(Watering(plant: names[index], when: moment(day, 9),
                                    left: levels[index], extra: wet ? true : nil))
                levels[index] = 1
            }
        }
        let now = moment(30, 20)
        dry(to: now)
        let rooms = [Room(name: "Т", plants: levels.indices.map {
            plantNamed(names[$0], moisture: levels[$0], dryingDays: periods[$0])
        })]
        return (Score.of(log, rooms: rooms, now: now, fair: fair, calendar: utc),
                Gardener.of(log: log, quests: 0, medals: 0, fair: fair),
                Week.of(moment(29, 12), log: log, rooms: rooms, now: now,
                        fair: fair, calendar: utc))
    }
    let need = simulate(daily: false)
    let every = simulate(daily: true)
    check(need.score.streak >= 30 && need.score.best >= 30,
          "по нужде: 30 дней — серия \(need.score.streak)")
    check(need.score.streak >= every.score.streak
          && need.score.best >= every.score.best,
          "по нужде серия не меньше, чем «каждый день»: "
          + "\(need.score.best) и \(every.score.best)")
    check(need.grower.experience >= every.grower.experience,
          "по нужде опыта не меньше: \(need.grower.experience) "
          + "и \(every.grower.experience)")
    let early = [Watering(plant: "п1", when: moment(3, 9), left: 0.5)]
    check(Gardener.of(log: early, quests: 0, medals: 0, fair: nil).experience
          == Gardener.pour
          && Gardener.of(log: early, quests: 0, medals: 0, fair: start)
          .experience == 0,
          "полив в норме опыта больше не даёт, прежде — давал")
    // Заморозка: один пропуск за неделю серию не рвёт, два — рвут.
    let once = simulate(daily: false, skip: [10])
    check(once.score.streak == need.score.streak - 1 && !once.score.broke,
          "один пропуск — серия держится (\(once.score.streak))")
    let twice = simulate(daily: false, skip: [10, 12])
    check(twice.score.streak < 20 && twice.score.best >= 10,
          "второй пропуск за неделю — серия заново, рекорд виден")
    let late = simulate(daily: false, skip: [29])
    check(late.score.streak == need.score.streak - 1,
          "вчерашний пропуск заморожен — серия не обнулилась")
    let broken = simulate(daily: false, skip: [27, 29])
    check(broken.score.streak <= 1 && broken.score.best >= 27,
          "серия прервалась — лучший результат остался")
    // Задания: «Ни одного пересохшего» вместо «Поливайте N дней».
    check(!Week.quests(for: 1, fair: true).contains(.days)
          && Week.quests(for: 1, fair: true).contains(.noDry)
          && Week.quests(for: 1) == Week.quests(for: 1, fair: false),
          "по честным правилам «дни с поливом» сменяет «ни одного пересохшего»")
    let dry = Week.dry(utc.dateInterval(of: .weekOfYear, for: moment(29, 12))!,
                       log: [Watering(plant: "п", when: moment(25, 9),
                                      left: 0.1)],
                       rooms: [Room(name: "Т", plants: [
                           plantNamed("п", moisture: 0, dryingDays: 3)])],
                       now: moment(30, 20), calendar: utc)
    check(dry.failed, "сухое и неполитое — задание недели сорвано")
    check(Quest.noDry.title(7) == "Ни одного пересохшего растения 7 дней",
          "задание — «Ни одного пересохшего растения 7 дней»")
    // Миграция: дни с поливом до даты правил — по-прежнему, серия не
    // пересчитывается задним числом.
    let before = (0 ..< 10).map {
        Watering(plant: "п1", when: moment($0, 9), left: 0.9)
    }
    let rooms = [Room(name: "Т", plants: [
        plantNamed("п1", moisture: 0.8, dryingDays: 7)])]
    let cutoff = moment(10, 0)
    let migrated = Score.of(before, rooms: rooms, now: moment(10, 12),
                            fair: cutoff, calendar: utc)
    let previous = Score.of(before, rooms: rooms, now: moment(10, 12),
                            fair: nil, calendar: utc)
    check(migrated.streak >= previous.streak && migrated.best >= previous.best
          && previous.streak == 10,
          "серия до даты правил сохранилась: \(migrated.streak)")
    check(Gardener.of(log: before, quests: 2, medals: 1, fair: cutoff)
          == Gardener.of(log: before, quests: 2, medals: 1, fair: nil),
          "опыт за прежние поливы не пересчитан")
    let saved = UserDefaults(suiteName: "fair-test")!
    saved.removeObject(forKey: "fairSince")
    let first = Fair.start(store: saved, now: start)
    check(first == start && Fair.start(store: saved, now: moment(5, 0)) == start,
          "дата правил запоминается при первом запуске")
    check(Rank(.streak, 2).toGo(2).hasPrefix("До «"), "сколько осталось — с двоеточием")
}

print("удаление с журналом:")
do {
    let yard = Garden(first: Seed.state)
    let kept = yard.state
    let day = Date().addingTimeInterval(-86_400)
    yard.restore(GardenState(owner: "", rooms: [Room(name: "Т", plants: [
        plantNamed("Ушёл", moisture: 0.3, dryingDays: 7),
        plantNamed("Остался", moisture: 0.3, dryingDays: 7),
    ])], savedAt: Date(), log: [
        Watering(plant: "Ушёл", when: day), Watering(plant: "Остался", when: day),
    ]))
    let gone = yard.remove("Ушёл")!
    yard.purge("Остался")
    check(yard.log.count == 2, "в отсчёте журнал цел; живому purge не страшен")
    yard.putBack(gone)
    yard.purge("Ушёл")
    check(yard.log.count == 2, "вернули — растение с историей")
    _ = yard.remove("Ушёл")
    yard.purge("Ушёл")
    check(yard.log.map(\.plant) == ["Остался"], "отсчёт кончился — журнал ушёл следом")
    yard.restore(kept)
}

print("архив и просрочка:")
do {
    let yard = Garden(first: Seed.state)
    let kept = yard.state
    let now = Date()
    yard.restore(GardenState(owner: "", rooms: [Room(name: "Т", plants: [
        plantNamed("Погиб", moisture: 0.05, dryingDays: 7),
        plantNamed("Живой", moisture: 0.5, dryingDays: 7),
    ], key: "room-t")], savedAt: now, log: [
        Watering(plant: "Погиб", when: now.addingTimeInterval(-10 * 86_400)),
    ]))
    check(yard.wateringLabel(yard.plant(id: "Погиб")!, now: now)
          == "Просрочено 3 дн · Можно полить сейчас"
          && yard.plant(id: "Погиб")!.status == .urgent,
          "просрочено — днями, тем же статусом «сухо»")
    check(yard.wateringLabel(yard.plant(id: "Живой")!, now: now)
          == yard.plant(id: "Живой")!.nextWateringText,
          "не просрочено — обычная подпись")
    check(MoistureStatus.overdue(last: nil, period: 7, now: now) == 0,
          "без полива в журнале просрочку не выдумываем")
    let before = Score.of(yard.log, rooms: yard.rooms, now: now, fair: now)
    yard.retire("Погиб", at: now)
    check(yard.plant(id: "Погиб") == nil && yard.archive.count == 1
          && yard.archive[0].plant.archived == now && yard.log.count == 1,
          "в архив — из комнат, журнал сохранился")
    check(MoistureStatus.needsWater(in: yard.rooms).isEmpty
          && Almanac.now(yard.rooms).count == 1,
          "архивный не просит воды и не в «Саду сегодня»")
    check(Score.of(yard.log, rooms: yard.rooms, now: now, fair: now).streak
          >= before.streak, "серия из-за архива не обнуляется")
    // Файл: архив пишется и читается; в старом файле его нет.
    let data = try! JSONEncoder().encode(yard.state)
    let read = try! JSONDecoder().decode(GardenState.self, from: data)
    check(read.archive.map(\.plant.id) == ["Погиб"]
          && read.archive[0].plant.archived != nil,
          "архив в файле")
    var json = try! JSONSerialization.jsonObject(with: data) as! [String: Any]
    json.removeValue(forKey: "archive")
    let old = try! JSONDecoder().decode(GardenState.self,
        from: try! JSONSerialization.data(withJSONObject: json))
    check(old.archive.isEmpty, "файл прежней сборки — архив пустой")
    // Общий сад: архивный едет в записи растения с отметкой правки.
    let whole = yard.whole
    check(whole.count == 1 && whole[0].plants.count == 2
          && whole[0].plants.contains { $0.archived != nil },
          "для iCloud — сад целиком, с архивом")
    let body = Family.body(whole[0].plants.first { $0.id == "Погиб" }!,
                           in: whole[0], at: now)
    let sent = try! JSONDecoder().decode(Family.PlantBody.self,
                                         from: try! JSONEncoder().encode(body))
    check(sent.plant.archived != nil && sent.plant.edited == now,
          "запись растения несёт архив и отметку правки")
    // Другой телефон: у него растение живое, правка архива новее — архив.
    var theirs = [Room(name: "Т", plants: [
        plantNamed("Погиб", moisture: 0.05, dryingDays: 7),
    ], key: "room-t")]
    var theirLog: [Watering] = []
    var book = Family.Book()
    var arrival = Family.Arrival()
    arrival.plants = [body]
    _ = Family.apply(arrival, to: &theirs, log: &theirLog, book: &book,
                     me: nil, now: now)
    check(theirs[0].plants.first?.archived != nil,
          "слияние: поздняя правка архива побеждает")
    let split = Garden.split(theirs, living: theirs)
    check(split.rooms[0].plants.isEmpty && split.archive.count == 1,
          "пришедший архив уходит из комнат в архив")
    yard.adopt(rooms: whole, log: yard.log, recast: false)
    check(yard.archive.count == 1 && yard.rooms[0].plants.map(\.id) == ["Живой"],
          "свой сад целиком — обратно в комнаты и архив")
    yard.revive("Погиб", at: now.addingTimeInterval(60))
    check(yard.plant(id: "Погиб")?.archived == nil && yard.archive.isEmpty
          && yard.rooms.count == 1,
          "«Вернуть из архива» — в свою комнату")
    yard.retire("Погиб", at: now)
    yard.adopt(rooms: [Room(name: "Т", plants: [
        plantNamed("Живой", moisture: 0.5, dryingDays: 7),
        plantNamed("Погиб", moisture: 0.5, dryingDays: 7),
    ], key: "room-t")], log: yard.log, recast: false)
    check(yard.archive.isEmpty && yard.plant(id: "Погиб") != nil,
          "вернули из архива на другом телефоне — вернулось и здесь")
    yard.restore(kept)
}

print("блок «Сегодня»:")
do {
    let rooms = [Room(name: "Т", plants: [
        plantNamed("Сухой", moisture: 0.05, dryingDays: 7),
        plantNamed("Влажный", moisture: 0.9, dryingDays: 10),
        plantNamed("Средний", moisture: 0.5, dryingDays: 6),
    ], key: "room-t")]
    check(MoistureStatus.needsWater(in: rooms).map(\.id) == ["Сухой"],
          "ждёт воды один — кнопка «Полить всех (1)»")
    let calm = [Room(name: "Т", plants: Array(rooms[0].plants.dropFirst()),
                     key: "room-t")]
    let next = MoistureStatus.soonest(in: calm)
    let days = calm[0].plants[1].daysUntilWatering
    check(next?.plant.id == "Средний" && next?.days == days && days > 1,
          "ближайший полив — у кого меньше дней до него")
    check(MoistureStatus.calmLine(in: calm)
          == "Всё в порядке · ближайший полив — Средний, "
              + MoistureStatus.inDays(days),
          "когда поливать некого — «Всё в порядке · ближайший полив — …»")
    check(MoistureStatus.calmLine(in: []) == "Всё в порядке",
          "в пустом саду — просто «Всё в порядке»")
    check(MoistureStatus.inDays(1) == "завтра" && MoistureStatus.inDays(4) == "через 4 дн",
          "когда: «завтра», «через N дн»")
}

print("отложить на день:")
do {
    let yard = Garden(first: Seed.state)
    let kept = yard.state
    let now = Date()
    yard.restore(GardenState(owner: "", rooms: [Room(name: "Т", plants: [
        plantNamed("Сухой", moisture: 0.05, dryingDays: 7),
        plantNamed("Влажный", moisture: 0.9, dryingDays: 10),
    ], key: "room-t")], savedAt: now, log: []))
    check(MoistureStatus.needsWater(in: yard.rooms).map(\.id) == ["Сухой"],
          "до отсрочки сухой ждёт воды")
    yard.snooze("Сухой", at: now)
    let dry = yard.plant(id: "Сухой")!
    check(dry.snoozed == now.addingTimeInterval(86_400) && dry.isSnoozed(at: now)
          && !dry.needsWaterToday
          && MoistureStatus.needsWater(in: yard.rooms).isEmpty,
          "отложенный на день не числится ждущим воды")
    check(!dry.isSnoozed(at: now.addingTimeInterval(86_401)),
          "через сутки отсрочка кончается")
    check(dry.moisture == 0.05 && yard.log.isEmpty && dry.edited != nil,
          "отсрочка не трогает влажность и журнал, но отмечена правкой")
    check(MoistureStatus.calmLine(in: yard.rooms, now: now)
          == "Всё в порядке · ближайший полив — Сухой, завтра",
          "отложенный — «завтра» в строке «Сегодня»")
    // Старый файл без поля читается, поле переживает запись.
    let json = try! JSONEncoder().encode(dry)
    var raw = try! JSONSerialization.jsonObject(with: json) as! [String: Any]
    check(raw["snoozed"] != nil, "поле едет в записи растения")
    raw["snoozed"] = nil
    let old = try! JSONDecoder().decode(
        Plant.self, from: JSONSerialization.data(withJSONObject: raw))
    check(old.snoozed == nil, "без поля в файле — не отложено")
    let back = try! JSONDecoder().decode(Plant.self, from: json)
    check(back.snoozed == dry.snoozed, "отсрочка переживает запись и чтение")
    check(yard.water("Сухой", at: now) != nil
          && yard.plant(id: "Сухой")?.snoozed == nil,
          "полив снимает отсрочку")
    yard.restore(kept)
}

// T-24: распорядок уведомлений — сад из 18 растений, весь уход включён.
do {
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC")!
    let start = utc.date(from: DateComponents(
        timeZone: utc.timeZone, year: 2026, month: 3, day: 2, hour: 20))!
    var rows: [Room] = []
    for roomIndex in 0 ..< 3 {
        var plants: [Plant] = []
        for index in 0 ..< 6 {
            var one = plantNamed("Р\(roomIndex)Р\(index)",
                                 moisture: 0.1 + 0.05 * Double(roomIndex * 6 + index),
                                 dryingDays: Double(3 + index * 2))
            one.care = Care(feedEvery: 2 + Double(index), sinceFed: 0,
                            repotEvery: 3, sinceRepot: 0,
                            duties: [.mist: 1, .turn: 2, .wipe: 3],
                            dutiesSince: [:])
            plants.append(one)
        }
        rows.append(Room(name: "К\(roomIndex)", plants: plants))
    }
    for reserve in [0, 1] {
        var rules = Plan.Rules()
        rules.reserve = reserve
        let slots = Plan.slots(in: rows, now: start, rules: rules, calendar: utc)
        var perDay: [Date: Int] = [:]
        for slot in slots { perDay[utc.startOfDay(for: slot.at), default: 0] += 1 }
        check((perDay.values.max() ?? 0) <= 2 - reserve,
              "18 растений, весь уход, резерв \(reserve): не больше \(2 - reserve) в день")
        check(slots.allSatisfy { !Plan.quiet(Plan.minutes(of: $0.at, utc), rules) },
              "ни один пуш не попадает в тихие часы (резерв \(reserve))")
        check(slots.filter { $0.kind == .weekly }.count <= 1,
              "сводка по уходу — не больше одной")
        check(slots.allSatisfy { $0.at > start }, "всё в будущем")
        check(slots.contains { $0.kind == .morning }, "утреннее стоит")
    }
    let all = Plan.slots(in: rows, now: start, calendar: utc)
    let first = all.first { $0.kind == .morning }
    check(first.map { utc.component(.hour, from: $0.at) } == 9,
          "утреннее — в 09:00 по умолчанию")
    check(first?.body.hasPrefix("Полить сегодня: Р0Р0, Р0Р1 (+") == true,
          "утреннее называет двоих и «+n»: \(first?.body ?? "")")
    check(all.filter { $0.kind == .morning }.count <= Plan.reach.count,
          "утренних не больше, чем шагов в расписании")
    var late = Plan.Rules()
    late.morning = 23 * 60
    let shifted = Plan.slots(in: rows, now: start, rules: late, calendar: utc)
    check(shifted.first { $0.kind == .morning }
          .map { Plan.minutes(of: $0.at, utc) } == 8 * 60,
          "утреннее в тихие часы уезжает на конец тихих")
    let snoozed = Plan.slots(in: rows, now: start,
                             notBefore: utc.date(byAdding: .day, value: 1,
                                                 to: utc.startOfDay(for: start)),
                             calendar: utc)
    check(snoozed.first { $0.kind == .morning }
          .map { utc.startOfDay(for: $0.at) } == utc.date(
              byAdding: .day, value: 1, to: utc.startOfDay(for: start)),
          "«Завтра» — не раньше следующего утра")
    check(Plan.slots(in: [], now: start, calendar: utc).isEmpty,
          "пустой сад — ни одного пуша")
}

print("журнал событий:")
let ledger = UserDefaults(suiteName: "check.trail")!
ledger.removePersistentDomain(forName: "check.trail")
let trail = Journal(store: ledger)
check(trail.enabled == false, "по умолчанию выключен")
trail.note(.waterTap, "card")
check("\(trail.events.count)", "0", "выключенный не записывает")
trail.enabled = true
trail.waterTap(.card)
trail.note(.waterAll, "3")
check(trail.events.map(\.kind.rawValue).joined(separator: ","),
      "water_tap,water_all", "события идут по порядку, имена — как в плане")
check(trail.events.first?.detail ?? "—", "card", "откуда нажали")
trail.note(.waterTap, "Баксик у окна")
check(trail.events.last?.detail == nil,
      "кличка и русский текст в пометку не попадают")
trail.note(.permissionResult, "Notifications: GRANTED " + String(repeating: "x", count: 40))
check("\(trail.events.last?.detail?.count ?? 0)", "\(Journal.detailLimit)",
      "пометка короче предела, регистр — нижний")
check(Journal(store: ledger).events.count == trail.events.count
      && Journal(store: ledger).enabled, "журнал и выключатель пережили перезапуск")
for _ in 0 ..< Journal.limit + 20 { trail.note(.addPlantStarted) }
check("\(trail.events.count)", "\(Journal.limit)",
      "кольцо не растёт дальше предела")
check(trail.events.allSatisfy { $0.kind == .addPlantStarted },
      "вытесняются старые, а не новые")
trail.clear()
check(trail.events.isEmpty && Journal(store: ledger).events.isEmpty,
      "«Очистить» стирает и в памяти, и на диске")
check(trail.enabled, "очистка выключатель не трогает")
trail.observe(streak: 5)
trail.observe(streak: 6)
check(trail.events.isEmpty, "серия растёт — разрыва нет")
trail.observe(streak: 0)
check(trail.events.map(\.kind.rawValue).joined(), "streak_broken",
      "серия была и пропала — разрыв")
check(trail.events.last?.detail ?? "—", "6", "в пометке — длина прерванной серии")
trail.observe(streak: 0)
check("\(trail.events.count)", "1", "нулевая серия повторно разрывом не считается")
check(Journal.Kind.allCases.count == 9, "девять видов событий из плана")

print("часы: порог «влажно» вида:")
let pot04 = Wrist.Pot(id: "k", name: "k", room: "", moisture: 0.5, period: 20,
                       measured: true, wetFrom: 0.4)
let pot05 = Wrist.Pot(id: "f", name: "f", room: "", moisture: 0.5, period: 5,
                     measured: true)
check(pot04.wet && pot04.status == .wet,
      "у вида с порогом 0,4 половина — уже влажно: полив переспросит")
check(!pot05.wet && pot05.status == .ok, "без порога — общий, половина в норме")
check(Wrist.Pot(id: "o", name: "o", room: "", moisture: 0.5, period: 5,
                measured: nil).wetFrom == nil, "посылка прежней сборки без порога")

print("планетарий: точная орбита:")
do {
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(secondsFromGMT: 0)!
    let july = Date(timeIntervalSince1970: 1_784_000_000)
    func pour(_ left: Double?, extra: Bool? = nil, at back: Double = 0)
        -> Watering {
        Watering(plant: "К", when: july.addingTimeInterval(-back * 3_600),
                 left: left, extra: extra)
    }
    check(Precision.hit(pour(0.3)) == .bullseye, "20–40 % — в яблочко")
    check(Precision.hit(pour(0.2)) == .bullseye, "ровно 20 % — ещё в яблочко")
    check(Precision.hit(pour(0.1)) == .tight, "меньше 20 % — впритык")
    check(Precision.hit(pour(0)) == .tight, "досуха — впритык, не штраф")
    check(Precision.hit(pour(0.4)) == .early, "40 % и больше — рано")
    check(Precision.hit(pour(0.9)) == .early, "влажная земля — рано")
    check(Precision.hit(pour(nil)) == nil, "без доли воды — не оцениваем")
    check(Precision.hit(pour(0.3, extra: true)) == .early,
          "лишний полив — всегда рано, даже с «хорошей» долей")
    check(Precision.hit(pour(nil, extra: true)) == .early,
          "лишний без доли воды — тоже рано")

    var tally = Precision.Tally()
    tally.add(.bullseye)
    tally.add(.tight)
    check(tally.judged == 1 && tally.share == nil,
          "«впритык» в долю не входит; мало поливов — доли нет")
    tally.add(.bullseye)
    tally.add(.early)
    check(round2(tally.share ?? -1), "0.67", "две из трёх оценённых")

    let good = (0 ..< 4).map { pour(0.3, at: Double($0)) }
    let base = Precision.standing(good, now: july, side: .north,
                                  calendar: utc)
    check(base.share == 1, "четыре в яблочко — сто процентов")
    check(base.record == nil && !base.isRecord,
          "четырёх оценённых поливов для рекорда мало")
    let five = Precision.standing(good + [pour(0.25, at: 9)], now: july,
                                  side: .north, calendar: utc)
    check(five.record?.judged == 5 && five.isRecord, "пять — рекорд сезона")
    var worse = five
    for extra in 1 ... 6 {
        let flooded = Precision.standing(
            good + [pour(0.25, at: 9)] + (0 ..< extra).map {
                pour(0.8, at: Double(20 + $0))
            }, now: july, side: .north, calendar: utc)
        check((flooded.share ?? 1) < (worse.share ?? 1),
              "каждый лишний полив только снижает долю")
        worse = flooded
    }
    let late = Precision.standing(
        good + [pour(0.25, at: 9)] + (0 ..< 5).map {
            pour(0.05, at: Double(20 + $0))
        }, now: july, side: .north, calendar: utc)
    check(late.share == five.share, "запоздалые поливы долю не трогают")
    let kept = Precision.Record(share: 0.9, season: "2020-winter", judged: 8)
    let lower = Precision.standing(
        [pour(0.3), pour(0.3, at: 1), pour(0.9, at: 2)], now: july,
        side: .north, calendar: utc, kept: kept)
    check(lower.record == kept && !lower.isRecord,
          "рекорд с диска не сбить хуже; сезон не на рекорде")
    check(Precision.percent(2.0 / 3) == 67, "проценты целые")

    check(Precision.dried(0) && !Precision.dried(0.05),
          "тускнеет только досуха")
    let log = [pour(0.3, at: 0.1), pour(0.9, at: 0.2), pour(0.05, at: 0.3),
               pour(0.3, at: 5), pour(0.3, at: 0.4)]
    let fresh = Precision.fresh(log, since: nil, now: july)
    check(fresh.map(\.hit) == [.bullseye, .early, .bullseye],
          "свежие: яблочко и спотыкание, «впритык» и старые — без реакции")
    check(Precision.fresh(log, since: log[0].when, now: july).isEmpty,
          "показанное второй раз не играет")

    let suite = UserDefaults(suiteName: "check.skybook")!
    suite.removePersistentDomain(forName: "check.skybook")
    let book = SkyBook(store: suite)
    _ = book.standing(good + [pour(0.25, at: 9)], now: july, side: .north,
                      calendar: utc)
    _ = book.take(log, now: july)
    check(book.take(log, now: july).isEmpty, "реакции берутся один раз")
    let again = SkyBook(store: suite)
    check(again.state.record?.share == 1 && again.state.seen != nil,
          "книга неба переживает перезапуск")
    suite.set(Data("{}".utf8), forKey: "skyBook")
    check(SkyBook(store: suite).state == SkyState(),
          "пустая запись читается по умолчанию")
}

print("планетарий: обсерватория:")
do {
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(secondsFromGMT: 0)!
    // 2026-07-14 12:00 UTC.
    let noon = Date(timeIntervalSince1970: 1_784_030_400)
    func orbit(_ id: String, _ moisture: Double, _ period: Double,
               rank: Int) -> Orrery.Orbit {
        Orrery.Orbit(id: id, name: id, period: period, moisture: moisture,
                     radius: 0.5, rank: rank)
    }
    // «Б» ближе к лучу по углу (0,35), но срок у неё длинный: придёт
    // позже «А», у которой влажности больше, а круг короткий.
    let orbits = [orbit("А", 0.5, 2, rank: 0), orbit("Б", 0.35, 40, rank: 1),
                  orbit("В", 0.6, 10, rank: 2), orbit("Г", 0.9, 5, rank: 3),
                  orbit("Д", 0.95, 30, rank: 4), orbit("Е", 0.1, 3, rank: 5)]
    let cands = Observatory.candidates(orbits)
    check(cands.map(\.id) == ["Б", "А", "В", "Г"],
          "четыре ближайших к лучу по углу; уже сухая — не кандидат")
    check(Observatory.winner(cands)?.id == "А",
          "первой придёт та, у кого срок короче, а не та, что ближе по углу")
    check(Observatory.candidates([orbits[0]]).isEmpty,
          "одной планете вопрос не задают")

    let entry = Observatory.pick("А", from: cands, now: noon, calendar: utc)!
    check(entry.outcome == nil && entry.winner == "А", "ответ пока скрыт")
    check(abs(entry.reveal.timeIntervalSince(noon) - 0.6 * 86_400) < 1,
          "открывается, когда по часам придёт первая")
    check(Observatory.pick("Я", from: cands, now: noon, calendar: utc) == nil,
          "выбрать можно только из кандидаток")
    check(Observatory.settle(entry, now: noon).outcome == nil,
          "до срока — без ответа")
    let hit = Observatory.settle(entry, now: entry.reveal)
    check(hit.outcome == .hit, "угадал — звезда")
    let slow = Observatory.pick("Б", from: cands, now: noon, calendar: utc)!
    check(Observatory.settle(slow, now: slow.reveal).outcome == .miss,
          "выбрал не ту — промах")
    // Полив после выбора на ответ не влияет: итог решён в миг выбора.
    check(slow.winner == "А" && slow.picked == "Б",
          "победитель записан сразу, полив ничего не меняет")
    let far = [orbit("К", 0.9, 100, rank: 0), orbit("Л", 0.8, 100, rank: 1)]
    let late = Observatory.pick("К", from: Observatory.candidates(far),
                                now: noon, calendar: utc)!
    check(late.reveal == utc.startOfDay(for: noon).addingTimeInterval(2 * 86_400),
          "ответ открывается не позже конца следующего дня")
    check(Observatory.open([entry], now: noon.addingTimeInterval(3_600),
                           calendar: utc) == false
          && Observatory.open([entry], now: noon.addingTimeInterval(86_400),
                              calendar: utc),
          "один вопрос в день")

    func win(_ back: Int) -> Observatory.Entry {
        var one = entry
        let at = noon.addingTimeInterval(-Double(back) * 86_400)
        one.day = Observatory.dayKey(at, calendar: utc)
        one.outcome = .hit
        return one
    }
    check(Observatory.streak([win(0), win(1), win(2)], today: noon,
                             calendar: utc) == 3, "три верных дня подряд")
    check(Observatory.streak([win(1), win(2)], today: noon, calendar: utc) == 2,
          "сегодня ещё не отвечали — серия не рвётся")
    check(Observatory.streak([win(0), win(2)], today: noon, calendar: utc) == 1,
          "пропущенный день рвёт серию")
    check(Observatory.streak([win(3)], today: noon, calendar: utc) == 0,
          "давняя серия кончилась")

    let suite = UserDefaults(suiteName: "check.observatory")!
    suite.removePersistentDomain(forName: "check.observatory")
    let book = SkyBook(store: suite)
    check(book.question(orbits, now: noon, calendar: utc).count == 4,
          "вопрос дня задан")
    book.pick("А", from: cands, now: noon, speed: 1, calendar: utc)
    check(book.question(orbits, now: noon, calendar: utc).isEmpty,
          "второй вопрос в тот же день не задают")
    check(book.state.stars == 0, "до срока звезды нет")
    book.settle(now: entry.reveal.addingTimeInterval(1), calendar: utc)
    book.settle(now: entry.reveal.addingTimeInterval(2), calendar: utc)
    check(book.state.stars == 1 && book.state.bestStreak == 1,
          "звезда за верный ответ — один раз")
    let again = SkyBook(store: suite)
    check(again.state.stars == 1 && again.state.guesses.count == 1,
          "звёзды переживают перезапуск")
}

print("планетарий: редкие события:")
do {
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(secondsFromGMT: 0)!
    let noon = Date(timeIntervalSince1970: 1_784_030_400)  // 2026-07-14 12:00
    func pour(_ plant: String, _ left: Double?, back days: Double,
              extra: Bool? = nil) -> Watering {
        Watering(plant: plant, when: noon.addingTimeInterval(-days * 86_400),
                 left: left, extra: extra)
    }
    func grown(_ name: String, _ moisture: Double,
               added: DateComponents? = nil) -> Plant {
        var plant = plantNamed(name, moisture: moisture, dryingDays: 7)
        if let added { plant.addedOn = added }
        return plant
    }
    let calm = [grown("А", 0.8), grown("Б", 0.6)]
    check(Rare.aurora(calm, log: [pour("А", 0.3, back: 2)], now: noon,
                      calendar: utc), "неделя без сухих — северное сияние")
    check(Rare.aurora(calm, log: [pour("А", nil, back: 2)], now: noon,
                      calendar: utc), "полив без доли воды сиянию не мешает")
    check(!Rare.aurora([grown("А", 0.1), grown("Б", 0.6)], log: [], now: noon,
                       calendar: utc), "сухое растение сейчас — сияния нет")
    check(!Rare.aurora(calm, log: [pour("А", 0.1, back: 2)], now: noon,
                       calendar: utc), "поливали впритык — оно пересыхало")
    check(!Rare.aurora(calm, log: [pour("А", 0.9, back: 2)], now: noon,
                       calendar: utc),
          "ранний полив сияния не даёт: иначе награда за лишнее")
    check(!Rare.aurora(calm, log: [pour("А", 0.3, back: 2, extra: true)],
                       now: noon, calendar: utc), "лишний полив — тем более")
    check(Rare.aurora(calm, log: [pour("А", 0.9, back: 9)], now: noon,
                      calendar: utc), "ранний полив давнее недели не в счёт")
    let young = DateComponents(year: 2026, month: 7, day: 12)
    check(!Rare.aurora([grown("А", 0.8, added: young)], log: [], now: noon,
                       calendar: utc), "сад моложе недели без сияния")
    check(!Rare.aurora([], log: [], now: noon, calendar: utc),
          "пустому саду сияния нет")

    let fresh = [grown("Нов", 1, added: young),
                 grown("Был", 1, added: DateComponents(year: 2026, month: 7,
                                                       day: 11)),
                 grown("Завтра", 1, added: DateComponents(year: 2026,
                                                          month: 7, day: 15))]
    check(Rare.comets(fresh, now: noon, calendar: utc).map(\.name) == ["Нов"],
          "комета — растение не старше трёх дней")

    let parade = [pour("А", 0.3, back: 1), pour("Б", 0.1, back: 1),
                  pour("В", 0.25, back: 1)]
    check(Rare.meteors(parade, now: noon, calendar: utc)
            == ["2026-07-13": 3], "парад вчера, все вовремя — метеорный дождь")
    check(Rare.meteors(parade + [pour("Г", 0.9, back: 1)], now: noon,
                       calendar: utc).isEmpty,
          "один ранний полив отменяет дождь")
    check(Rare.meteors(parade + [pour("Г", 0.3, back: 1, extra: true)],
                       now: noon, calendar: utc).isEmpty,
          "лишний полив — тоже")
    check(Rare.meteors(Array(parade.prefix(2)), now: noon, calendar: utc)
            .isEmpty, "двое — ещё не парад")
    check(Rare.meteors([pour("А", 0.3, back: 0.1), pour("Б", 0.3, back: 0.1),
                        pour("В", 0.3, back: 0.1)], now: noon, calendar: utc)
            .isEmpty, "сегодняшний день ещё не кончился")

    let found = Rare.detect(plants: fresh + calm, log: parade, old: [],
                            now: noon, calendar: utc)
    check(Set(found.map(\.kind)) == [.comet, .meteor],
          "сияния нет (есть юные и сухие нет — но парад поливал впритык)")
    let suite = UserDefaults(suiteName: "check.rare")!
    suite.removePersistentDomain(forName: "check.rare")
    let book = SkyBook(store: suite)
    book.discover(plants: fresh, log: parade, now: noon, calendar: utc)
    check(book.unseen.count == 2, "новое записано, не показано")
    book.markShown()
    book.discover(plants: fresh, log: parade, now: noon, calendar: utc)
    check(book.unseen.isEmpty && book.state.events.count == 2,
          "каждое событие — один раз")
    check(SkyBook(store: suite).state.events.count == 2,
          "история переживает перезапуск")
    let old = [Rare.Event(kind: .aurora, key: "aurora:x",
                          when: noon.addingTimeInterval(-3 * 86_400))]
    check(Rare.detect(plants: calm, log: [], old: old, now: noon,
                      calendar: utc).isEmpty,
          "сияние не повторяется, пока не прошла новая неделя")
}

print("планетарий: тихая ночь:")
do {
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(secondsFromGMT: 0)!
    let noon = Date(timeIntervalSince1970: 1_784_030_400)  // 2026-07-14 12:00
    let late = noon.addingTimeInterval(11 * 3_600)  // 23:00
    let quiet = [plantNamed("А", moisture: 0.8, dryingDays: 7),
                 plantNamed("Б", moisture: 0.6, dryingDays: 7)]
    check(Calm.isCalm(quiet), "все в норме или влажно — тихая ночь")
    check(!Calm.isCalm(quiet + [plantNamed("В", moisture: 0.39,
                                           dryingDays: 7)]),
          "«скоро пить» — тишины нет")
    check(!Calm.isCalm([]), "пустой сад не тихий — отдыхать некому")
    let expected = 0.2 * quiet[1].period * 86_400
    check(abs((Calm.margin(quiet) ?? -1) - expected) < 1,
          "тишина продержится, пока первое не дойдёт до 40 %")
    check(Calm.margin([plantNamed("В", moisture: 0.3, dryingDays: 7)]) == nil,
          "нет тишины — нет и запаса")

    var book = Calm.Book()
    Calm.observe(&book, plants: quiet, now: late, calendar: utc)
    check(book.days.isEmpty && book.until != nil, "первый взгляд — только метка")
    Calm.observe(&book, plants: quiet, now: late.addingTimeInterval(7_200),
                 calendar: utc)
    check(book.days == ["2026-07-14": 3_600, "2026-07-15": 3_600],
          "два часа через полночь делятся по дням")
    var lapse = Calm.Book()
    let dry = [plantNamed("А", moisture: 0.3, dryingDays: 7)]
    Calm.observe(&lapse, plants: quiet, now: noon, calendar: utc)
    let gone = noon.addingTimeInterval(40 * 86_400)
    Calm.observe(&lapse, plants: dry, now: gone, calendar: utc)
    let counted = lapse.days.values.reduce(0, +)
    check(abs(counted - expected) < 2 && lapse.until == nil,
          "после долгого перерыва засчитано лишь то, что тишина держалась сама")
    Calm.observe(&lapse, plants: dry, now: gone.addingTimeInterval(3_600),
                 calendar: utc)
    check(abs(lapse.days.values.reduce(0, +) - counted) < 1,
          "без тишины время не копится")

    let seconds = 30 * 3_600.0
    var month = Calm.Book()
    month.days = ["2026-07-10": 43_200.0, "2026-07-11": 64_800.0,
                  "2026-06-30": 5_000.0]
    check(Calm.total(month, month: noon, log: [], calendar: utc) == seconds,
          "в месяц идут только его дни")
    let flooded = [Watering(plant: "А", when: noon.addingTimeInterval(
        -3 * 86_400), left: 0.9)]
    check(Calm.total(month, month: noon, log: flooded, calendar: utc)
            == 12 * 3_600,
          "день с ранним поливом покой не копит (11 июля)")
    let tight = [Watering(plant: "А", when: noon.addingTimeInterval(
        -3 * 86_400), left: 0.3)]
    check(Calm.total(month, month: noon, log: tight, calendar: utc) == seconds,
          "полив вовремя покой не трогает")
    let extra = [Watering(plant: "А", when: noon.addingTimeInterval(
        -3 * 86_400), left: 0.3, extra: true)]
    check(Calm.total(month, month: noon, log: extra, calendar: utc)
            == 12 * 3_600, "лишний полив — тем более")
    let parts = Calm.split(30 * 3_600)
    check(parts.days == 1 && parts.hours == 6, "сутки и часы")

    let chord = Spheres.calmChord()
    check(chord.count == Int((1.5 + Spheres.tail) * Double(Spheres.rate))
            * Spheres.channels, "аккорд короткий")
    check(chord.contains { abs($0) > 0.05 } && chord.allSatisfy {
        abs($0) <= 0.46 }, "слышен, но вдвое тише потолка")

    let suite = UserDefaults(suiteName: "check.calm")!
    suite.removePersistentDomain(forName: "check.calm")
    let sky = SkyBook(store: suite)
    sky.watch(plants: quiet, now: noon, speed: 1, calendar: utc)
    sky.watch(plants: quiet, now: noon.addingTimeInterval(10), speed: 1,
              calendar: utc)
    check(sky.state.calm.last == noon, "чаще раза в минуту не пишем")
    sky.watch(plants: quiet, now: noon.addingTimeInterval(3_600), speed: 1,
              calendar: utc)
    check(sky.quiet(log: [], now: noon, calendar: utc) == 3_600,
          "час покоя набежал")
    check(sky.chordDue(now: noon, calendar: utc)
          && !sky.chordDue(now: noon.addingTimeInterval(60), calendar: utc),
          "аккорд — раз в день")
    check(SkyBook(store: suite).state.calm.days.count == 1,
          "время покоя переживает перезапуск")
}

print("журнал: правка даты, «полил вчера», пересчёт:")
do {
    let now = Date(timeIntervalSince1970: 1_784_030_400)  // 2026-07-14 12:00
    let day: TimeInterval = 86_400
    let yard = Garden(first: Seed.state)
    let id = yard.rooms[0].plants[0].id
    yard.rooms[0].plants[0].dryingDays = 10
    yard.rooms[0].plants[0].sensor = nil
    yard.rooms[0].plants[0].source = nil
    for entry in yard.log.filter({ $0.plant == id }) {
        yard.forget(entry, now: now)
    }
    let period = yard.plant(id: id)!.period
    yard.water(id, at: now, anyway: true)
    let before = yard.plant(id: id)!.daysUntilWatering
    check(yard.retime(Watering(plant: id, when: now), to: now - day, now: now),
          "дату можно сдвинуть на вчера")
    check(yard.plant(id: id)!.daysUntilWatering == before - 1,
          "правка на вчера — до полива на день меньше")
    check(!yard.retime(Watering(plant: id, when: now - day),
                       to: now + 60, now: now),
          "дата в будущем — отказ")
    check(!yard.retime(Watering(plant: id, when: now - day),
                       to: now - 91 * day, now: now),
          "старше девяноста дней — отказ")
    check(yard.addPast(id, at: now - 2 * day, now: now),
          "«полил вчера» добавляет прошлый полив")
    let count = yard.log.count
    check(!yard.addPast(id, at: now - day + 300, now: now)
          && yard.log.count == count,
          "полив в пределах десяти минут — тот же, второй записи нет")
    let latest = yard.log.filter({ $0.plant == id }).map(\.when).max()
    check(latest == now - day, "последний полив — вчерашний")
    check(yard.log.last(where: { $0.plant == id })?.when == latest,
          "внесённый задним числом полив не заслоняет последний в карточке")
    yard.forget(Watering(plant: id, when: now - day), now: now)
    let left = yard.plant(id: id)!.moisture
    check(abs(left - max(0, 1 - 2 / period)) < 1e-9,
          "забыли последний полив — влажность по позавчерашнему")
}

print("обратная связь от почвы:")
do {
    let now = Date(timeIntervalSince1970: 1_784_030_400)  // 2026-07-14 12:00
    let day: TimeInterval = 86_400
    let yard = Garden(first: Seed.state)
    let id = yard.rooms[0].plants[0].id
    yard.rooms[0].plants[0].dryingDays = 10
    yard.rooms[0].plants[0].sensor = nil
    yard.rooms[0].plants[0].source = nil
    for entry in yard.log.filter({ $0.plant == id }) {
        yard.forget(entry, now: now)
    }
    yard.rooms[0].plants[0].moisture = 0.5
    let bare = SoilNote.reason(for: yard.plant(id: id)!, log: [], now: now)
    check(bare.hasPrefix("По расчёту") && bare.contains(yard.plant(id: id)!.species),
          "без полива — расчёт и вид")
    yard.rooms[0].plants[0].moisture = 0.9
    check(SoilNote.reason(for: yard.plant(id: id)!, log: [], now: now)
          .contains("влажная"), "влажная земля — строка про влажность")
    yard.water(id, at: now - 2 * day, anyway: true)
    yard.rooms[0].plants[0].moisture = 0.5
    check(SoilNote.reason(for: yard.plant(id: id)!, log: yard.log, now: now)
          .contains("2 дн назад"), "расчёт — дни от последнего полива")

    yard.water(id, at: now - day, anyway: true)
    let first = Watering(plant: id, when: now - 2 * day)
    let second = Watering(plant: id, when: now - day)
    check(SoilNote.suggest(for: yard.plant(id: id)!, log: yard.log) == nil,
          "без ответов — предложения нет")
    yard.note(soil: .wet, for: first)
    check(SoilNote.suggest(for: yard.plant(id: id)!, log: yard.log) == nil,
          "один ответ — ещё не повод")
    yard.note(soil: .wet, for: second)
    check(SoilNote.suggest(for: yard.plant(id: id)!, log: yard.log) == 11,
          "два «влажно» подряд — N+1")
    check(yard.plant(id: id)!.dryingDays == 10,
          "срок не меняется, пока не нажали «Изменить»")
    yard.note(soil: .dry, for: first)
    yard.note(soil: .dry, for: second)
    check(SoilNote.suggest(for: yard.plant(id: id)!, log: yard.log) == 9,
          "два «сухо» подряд — N−1")
    yard.note(soil: .fine, for: second)
    check(SoilNote.suggest(for: yard.plant(id: id)!, log: yard.log) == nil,
          "«в самый раз» — предложения нет")

    yard.rooms[0].plants[0].sensor = Sensor(kind: .flora, id: "s", name: "Flower care")
    do {
        let sensored = yard.rooms[0].plants[0]
        let sid = sensored.id
        check(sensored.estimated || SoilNote.reason(for: sensored, log: [],
                                                    now: now).hasPrefix("По датчику"),
              "с датчиком — строка про датчик")
        yard.water(sid, at: now - 2 * day, anyway: true)
        yard.water(sid, at: now - day, anyway: true)
        yard.note(soil: .wet, for: Watering(plant: sid, when: now - 2 * day))
        yard.note(soil: .wet, for: Watering(plant: sid, when: now - day))
        check(SoilNote.suggest(for: yard.plant(id: sid)!, log: yard.log) == nil,
              "растение с датчиком — предложения нет")
    }

    let old = try? JSONDecoder().decode(
        Watering.self, from: Data("{\"plant\":\"pr\",\"when\":700000000}".utf8))
    check(old?.plant == "pr" && old?.soil == nil,
          "старый журнал без «soil» читается")
}

// MARK: - Погода, пропуски и пауза (T-41, T-44)
do {
    var clock = Calendar(identifier: .gregorian)
    clock.timeZone = TimeZone(identifier: "UTC")!
    let noon = clock.date(from: DateComponents(year: 2026, month: 7, day: 10,
                                               hour: 12))!
    let yesterday = noon.addingTimeInterval(-12 * 3_600)
    var beds = Room(name: "Грядки", plants: [
        plantNamed("Томат", moisture: 0.1, dryingDays: 6),
    ])
    beds.dacha = true
    let kitchen = Room(name: "Кухня", plants: [
        plantNamed("Базилик", moisture: 0.1, dryingDays: 4),
    ])
    let rooms = [kitchen, beds]
    func pushes(_ rules: Plan.Rules, _ plant: String) -> Bool {
        Plan.slots(in: rooms, now: noon, rules: rules, calendar: clock)
            .contains { $0.ids.contains(plant) }
    }

    // Дождь 6 мм вчера: уличный полив молчит, комнатный — нет.
    var rain = Plan.Rules()
    rain.rain = Dacha.Rainfall(counted: yesterday, checked: noon,
                               soaked: yesterday, millimeters: 6)
    check(!pushes(rain, "Томат"), "дождь 6 мм вчера — уличный полив не в пуше")
    check(pushes(rain, "Базилик"), "комнатный Базилик под дождём — пуш есть")
    let skipped = Plan.held(in: rooms, now: noon, rules: rain, calendar: clock)
    check(skipped.map(\.plant) == ["Томат"] && skipped.first?.reason == .rain
          && skipped.first?.millimeters == 6,
          "пропуск записан: Томат, дождь, 6 мм")
    check(Garden.skipKeep == 60, "в записях растения не больше 60")
    check(Plan.Pause(until: noon, scope: .garden).holds(yesterday, room: "x",
                                                         plant: "x"),
          "пауза держит до срока")

    // Нет погоды или она старше шести часов — пуш как обычно.
    check(pushes(Plan.Rules(), "Томат"), "погоды нет — уличный пуш есть")
    var old = Plan.Rules()
    old.rain = Dacha.Rainfall(counted: yesterday, checked: noon
                              .addingTimeInterval(-7 * 3_600),
                              soaked: yesterday, millimeters: 6)
    check(pushes(old, "Томат"), "погода старше шести часов — пуш есть")

    // Заморозок и зима.
    var cold = Plan.Rules()
    cold.rain = Dacha.Rainfall(counted: noon, checked: noon, frost: true)
    check(!pushes(cold, "Томат") && pushes(cold, "Базилик"),
          "заморозок — уличный полив молчит, комнатный идёт")
    check(Plan.held(in: rooms, now: noon, rules: cold, calendar: clock)
          .first?.reason == .frost, "заморозок записан")
    check(Dacha.frosted([Dacha.Hour(start: noon, millimeters: 0, chance: 0,
                                    temperature: 1)], now: noon),
          "прогноз до 1 °C — заморозок")
    check(!Dacha.frosted([Dacha.Hour(start: noon, millimeters: 0, chance: 0,
                                     temperature: 5)], now: noon),
          "прогноз 5 °C — без заморозка")
    var winter = Plan.Rules()
    winter.winter = true
    check(!pushes(winter, "Томат") && pushes(winter, "Базилик"),
          "зимой уличные отдыхают, комнатные — нет")
    check(Plan.held(in: rooms, now: noon, rules: winter, calendar: clock)
          .first?.reason == .winter, "зима записана")

    // Растение, отложенное на неделю, молчит, пока срок не вышел.
    var snoozed = kitchen
    snoozed.plants[0].snoozed = noon.addingTimeInterval(7 * 86_400)
    let quiet = Plan.slots(in: [snoozed], now: noon, calendar: clock)
    check(quiet.filter { $0.kind == .morning }
          .allSatisfy { $0.at >= noon.addingTimeInterval(7 * 86_400) },
          "«На неделю» — Базилик молчит семь дней")

    // Пауза: весь сад — ни одного пуша до срока; потом пуши идут.
    var paused = Plan.Rules()
    let until = clock.date(byAdding: .day, value: 3, to: noon)!
    paused.pause = Plan.Pause(until: until, scope: .garden, trip: true)
    let during = Plan.slots(in: rooms, now: noon, rules: paused, calendar: clock)
    check(during.allSatisfy { $0.at >= until },
          "пауза на три дня — ни одного пуша раньше срока")
    var ended = Plan.Rules()
    ended.pause = Plan.Pause(until: yesterday, scope: .garden)
    check(pushes(ended, "Томат") && pushes(ended, "Базилик"),
          "после паузы пуши идут")
    var roomPause = Plan.Rules()
    roomPause.pause = Plan.Pause(until: until, scope: .room("Кухня"))
    let roomSlots = Plan.slots(in: rooms, now: noon, rules: roomPause,
                               calendar: clock)
    check(!roomSlots.contains { $0.kind == .morning && $0.at < until
                                && $0.ids.contains("Базилик") }
          && pushes(roomPause, "Томат"),
          "пауза по комнате — только её растения молчат")
}

// MARK: - Файл сада: копия, карантин и «не записалось» (T-42)

do {
    var clock = Calendar(identifier: .gregorian)
    clock.timeZone = TimeZone(identifier: "Europe/Berlin")!
    for (month, day) in [(3, 29), (10, 25)] {
        let midnight = clock.date(from: DateComponents(year: 2026, month: month, day: day))!
        let morning = Plan.moment(midnight, days: 0, minutes: 540, clock)
        check(Plan.minutes(of: morning, clock) == 540,
              "переход на летнее и зимнее время: напоминание в 09:00")
    }

    let now = clock.date(from: DateComponents(year: 2026, month: 7, day: 1,
                                              hour: 10, second: 30))!
    let first = plantNamed("А", moisture: 0.1, dryingDays: 4)
    var second = plantNamed("Б", moisture: 0.1, dryingDays: 4)
    second.sensor = Sensor(kind: .home, id: "s", name: "Датчик",
                           last: Reading(moisture: 18, when: now))
    second.source = .sensor
    let folder = scratchFolder("batch")
    defer { Store.testing = nil; try? FileManager.default.removeItem(at: folder) }
    let yard = Garden(first: GardenState(owner: "", rooms: [
        Room(name: "Окно", plants: [first, second])
    ], savedAt: now))
    yard.save()
    let pours = yard.waterNeeded(at: now)
    let before = Store.decode(try! Data(contentsOf: Store.copy!))
    check(before?.log.isEmpty == true && Store.read()?.log.count == 2,
          "массовый полив записан целиком, в копии — исходный сад")
    yard.unwater(pours)
    check(yard.log.isEmpty && yard.plant(id: "Б")?.estimated == false,
          "отмена массового полива возвращает измерение датчика")
    check(Store.decode(try! Data(contentsOf: Store.copy!))?.log.count == 2,
          "отмена массового полива записана целиком")
    let yesterday = now.addingTimeInterval(-86_400)
    check(yard.addPast(first.id, at: yesterday, now: now), "первый полив задним числом")
    yard.forget(Watering(plant: first.id, when: yesterday), now: now,
                previousMoisture: first.moisture)
    check(yard.plant(id: first.id)?.moisture == first.moisture,
          "отмена первого «Полил вчера» вернула исходную влажность")
    let until = now.addingTimeInterval(3600)
    yard.postpone(["Б"], until: until, repeatWhenDue: true)
    let loaded = Garden()
    let repeated = Plan.slots(in: loaded.rooms, now: now, calendar: clock)
    check(repeated.first?.ids == ["Б"] && repeated.first?.at == until.addingTimeInterval(30),
          "«На час» для сухого датчика повторяет в ближайшую полную минуту после отсрочки")
    loaded.setHushed(true, for: ["Б"])
    check(!Plan.slots(in: loaded.rooms, now: now, calendar: clock)
        .contains { $0.ids.contains("Б") }, "отключённые напоминания не возвращаются")
    loaded.setHushed(false, for: ["Б"])
    check(Plan.slots(in: loaded.rooms, now: now, calendar: clock).first?.ids == ["Б"],
          "уведомления растения можно включить обратно")
    let moment = now.addingTimeInterval(-86_400)
    loaded.water("А", at: moment, receivedAt: now)
    let delayed = loaded.plant(id: "А")!
    check(abs(delayed.moisture - (1 - 1 / delayed.period)) < 1e-9,
          "полив с часов: прошедшие сутки учтены при получении")
    loaded.relocate("Б", to: "Полка")
    let oldRoom = Store.decode(try! Data(contentsOf: Store.copy!))?.rooms.first
    check(oldRoom?.plants.count == 2 && loaded.roomName(of: "Б") == "Полка",
          "перенос не оставляет копию сада без растения")
}

func pickKind(_ pick: Store.Pick) -> String {
    switch pick {
    case .main: "main"
    case .copy: "copy"
    case .absent: "absent"
    case .locked: "locked"
    case .broken: "broken"
    }
}
func scratchFolder(_ name: String) -> URL {
    let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("sprout-\(name)-\(UUID().uuidString)")
    try! FileManager.default.createDirectory(at: folder,
                                             withIntermediateDirectories: true)
    Store.testing = folder
    return folder
}
func brokenFiles(in folder: URL) -> [String] {
    (try? FileManager.default.contentsOfDirectory(atPath: folder.path))?
        .filter { $0.hasPrefix("garden-broken-") } ?? []
}

do {
    let junk = Data("не json".utf8)
    let good = try! JSONEncoder().encode(
        GardenState(owner: "", rooms: [], savedAt: Date()))
    check(pickKind(Store.pick(main: nil, copy: good, exists: false)) == "absent",
          "нет основного файла — сад заново, копию не подменяем")
    check(pickKind(Store.pick(main: nil, copy: good, exists: true)) == "locked",
          "файл есть, а не читается (закрыт) — сад не трогаем, копию не берём")
    check(pickKind(Store.pick(main: nil, copy: nil, exists: true)) == "locked",
          "закрыт и без копии — тоже не трогаем")
    check(pickKind(Store.pick(main: good, copy: junk, exists: true)) == "main",
          "основной читается — копия не нужна")
    check(pickKind(Store.pick(main: junk, copy: good, exists: true)) == "copy",
          "основной битый, копия читается — берём копию")
    check(pickKind(Store.pick(main: junk, copy: junk, exists: true)) == "broken",
          "оба битые — не подменяем молча")
    check(pickKind(Store.pick(main: junk, copy: nil, exists: true)) == "broken",
          "битый без копии — тоже спрашиваем")
}

do {
    let folder = scratchFolder("copy")
    defer { Store.testing = nil; try? FileManager.default.removeItem(at: folder) }
    let home = Garden(first: Seed.state)
    home.save()
    let count = home.plantCount
    let good = try! Data(contentsOf: Store.garden!)
    try! good.write(to: Store.copy!, options: .atomic)
    try! Data("сломано".utf8).write(to: Store.garden!, options: .atomic)

    let restored = Garden(first: Seed.blank)
    check(!restored.damaged && restored.plantCount == count,
          "битый основной + хорошая копия — сад из копии")
    check(Store.read() != nil, "основной файл снова читается")
    check(brokenFiles(in: folder).count == 1,
          "битый основной отложен в garden-broken-<дата>.json, не стёрт")
}

do {
    let folder = scratchFolder("broken")
    defer { Store.testing = nil; try? FileManager.default.removeItem(at: folder) }
    let junk = Data("сломано целиком".utf8)
    try! junk.write(to: Store.garden!, options: .atomic)
    try! junk.write(to: Store.copy!, options: .atomic)

    let broke = Garden(first: Seed.blank)
    check(broke.damaged, "оба битые — сад спрашивает, а не становится пустым молча")
    let kept = brokenFiles(in: folder)
    check(kept.count == 1 && (try? Data(contentsOf: folder.appendingPathComponent(kept[0]))) == junk,
          "битый файл сохранён байт в байт, ничего не удалено")
    check(!broke.restoreCopy(), "копия тоже не читается — восстановить нельзя")
    broke.save()
    check(Store.read() == nil, "пока спрашиваем о восстановлении, фон не записывает пустой сад")
    broke.startOver()
    check(!broke.damaged && Store.read() != nil,
          "«Начать заново» — пустой сад записан, вопрос закрыт")
    check(!Garden(first: Seed.blank).damaged,
          "при следующем запуске вопроса нет — одноразово")
}

do {
    let folder = scratchFolder("keep")
    defer { Store.testing = nil; try? FileManager.default.removeItem(at: folder) }
    let garden = Garden(first: Seed.state)
    garden.save()
    garden.save()
    check(Store.decode(try! Data(contentsOf: Store.copy!)) != nil,
          "перед каждой записью прежний хороший файл уходит в копию")
}

do {
    let folder = scratchFolder("write")
    defer { Store.testing = nil; try? FileManager.default.removeItem(at: folder) }
    // Папки нет — записать файл не выйдет (а файла нет, так что не закрыт).
    Store.testing = folder.appendingPathComponent("missing", isDirectory: true)
    let garden = Garden(first: Seed.state)
    let count = garden.plantCount
    garden.save()
    check(garden.saveFailed && garden.plantCount == count,
          "не записалось — флаг поднят, сад в памяти цел")
    try! FileManager.default.createDirectory(at: Store.testing!,
                                             withIntermediateDirectories: true)
    garden.save()
    check(!garden.saveFailed && Store.read() != nil,
          "записалось — флаг снят")
}

do {
    let folder = scratchFolder("locked")
    defer { Store.testing = nil; try? FileManager.default.removeItem(at: folder) }
    // Файл есть, но не читается (закрыт): сад пустой, поверх не пишем.
    try! FileManager.default.createDirectory(at: Store.garden!,
                                             withIntermediateDirectories: true)
    let garden = Garden(first: Seed.state)
    check(garden.locked, "закрыт — флаг поднят")
    garden.save()
    check(!garden.saveFailed && FileManager.default.fileExists(atPath: Store.garden!.path),
          "закрыт — не пишем поверх, без ошибки записи")
    try! FileManager.default.removeItem(at: Store.garden!)
    garden.unlock()
    check(!garden.locked, "открыли телефон — флаг снят")
    garden.save()
    check(Store.read() != nil, "после открытия сад записывается")
}

// MARK: - Полив не зависит от ИИ (T-45)

do {
    // Muse в сборку модели не входит (нет в model-files.txt): полив и
    // статусы считаются без неё. Проверяем результат на фиксированном саде.
    let rooms = [Room(name: "Кухня", plants: [
        plant(moisture: 0.1, dryingDays: 4),
        plantNamed("Базилик", moisture: 0.9, dryingDays: 7),
    ])]
    let due = MoistureStatus.needsWater(in: rooms).map(\.id)
    check(due == ["x"], "полив: сухое растение к поливу, влажное — нет")
    check(MoistureStatus.pourable(in: rooms).map(\.id) == due,
          "«Полить всех» берёт тех же, что к поливу — ИИ не нужен")
}

// MARK: - Фото и заметки растения (T-47)

do {
    // Сад прежней сборки — без лент: поля не пишутся и читаются пустыми.
    let old = plantNamed("Баксик", moisture: 0.5, dryingDays: 6)
    let data = try! JSONEncoder().encode(old)
    let text = String(decoding: data, as: UTF8.self)
    check(!text.contains("snapLog") && !text.contains("jotLog"),
          "пустые ленты не пишутся в JSON — сады читаются как прежде")
    let back = try? JSONDecoder().decode(Plant.self, from: data)
    check(back?.snaps.isEmpty == true && back?.jots.isEmpty == true,
          "старый растение без лент читается, ленты пусты")

    let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("sprout-journal-\(UUID().uuidString)")
    try! FileManager.default.createDirectory(at: folder,
                                             withIntermediateDirectories: true)
    Store.testing = folder
    defer {
        Store.testing = nil
        try? FileManager.default.removeItem(at: folder)
    }
    let yard = Garden(first: Seed.state)
    yard.rooms = [Room(name: "Кухня", plants: [
        plantNamed("Баксик", moisture: 0.5, dryingDays: 6),
    ])]
    let may = Date(timeIntervalSince1970: 1_715_000_000)
    let june = may.addingTimeInterval(30 * 86_400)
    yard.addSnap("Баксик", file: "june.jpg", date: june)
    yard.addSnap("Баксик", file: "may.jpg", date: may)
    check(yard.rooms[0].plants[0].snaps.map(\.file) == ["may.jpg", "june.jpg"],
          "снимки по дате — старый первым")
    yard.addJot("Баксик", text: "  Пересадил  ", date: june)
    yard.addJot("Баксик", text: "Посадил", date: may)
    yard.addJot("Баксик", text: "   ", date: june)
    let jotted = yard.rooms[0].plants[0]
    check(jotted.jots.map(\.text) == ["Посадил", "Пересадил"],
          "заметки по дате, текст обрезан, пустая не пишется")
    yard.note("Баксик", "Старая заметка")
    check(yard.rooms[0].plants[0].journal.first?.text == "Старая заметка",
          "старая заметка — первой в ленте")
    yard.removeJot("Баксик", jotted.jots[0])
    check(yard.rooms[0].plants[0].jots.map(\.text) == ["Пересадил"],
          "removeJot убирает одну заметку")
    yard.removeSnap("Баксик", file: "may.jpg")
    check(yard.rooms[0].plants[0].snaps.map(\.file) == ["june.jpg"],
          "removeSnap убирает снимок из ленты")
    check(yard.rooms[0].plants[0].files.contains("june.jpg")
          && !yard.rooms[0].plants[0].files.contains("may.jpg"),
          "файлы растения — и снимки ленты, и убранного нет")
    yard.addSnap("Баксик", file: "gone.jpg")
    let removed = yard.remove("Баксик")
    check(removed != nil, "растение убрано — в отсчёт «Вернуть»")
    check(removed?.plant.files.contains("gone.jpg") == true,
          "удаление насовсем берёт файлы снимков ленты")
}

// MARK: - Поливы с диска: виджет пишет сад, пока приложение спит

do {
    func when(_ seconds: Double) -> Date { noon.addingTimeInterval(seconds) }
    let mine = [Watering(plant: "А", when: when(0), id: "a1")]
    // Полив кнопкой в виджете — только на диске: появляется в журнале.
    let widget = Watering(plant: "Б", when: when(600))
    let grew = Twin.merge(mine, disk: [mine[0], widget])
    check(grew.log.count == 2 && grew.added == [widget],
          "полив только на диске — появляется, свой не дублируется")
    // Одинаковый в обоих (тот же номер) — не дублируется.
    let same = Twin.merge(mine, disk: mine)
    check(same.log == mine && same.added.isEmpty,
          "одинаковый в обоих — не дублируется")
    // Тот же полив без номера (виджет) в пределах окна — тот же полив.
    let twin = Twin.merge([Watering(plant: "А", when: when(0))],
                          disk: [Watering(plant: "А", when: when(4 * 60))])
    check(twin.log.count == 1 && twin.added.isEmpty,
          "близнец в пределах десяти минут — не дублируется")
    let apart = Twin.merge([Watering(plant: "А", when: when(0))],
                           disk: [Watering(plant: "А", when: when(11 * 60))])
    check(apart.log.count == 2 && apart.added.count == 1,
          "за одиннадцать минут — второй полив")
    // Другое растение в ту же минуту — свой полив.
    let other = Twin.merge(mine, disk: [Watering(plant: "В", when: when(0))])
    check(other.log.count == 2, "другое растение в ту же минуту — не близнец")
    // Чужой полив встаёт по времени, а не в конец.
    let sorted = Twin.merge(
        [Watering(plant: "А", when: when(0)),
         Watering(plant: "А", when: when(3_600))],
        disk: [Watering(plant: "Б", when: when(1_800))])
    check(sorted.log.map(\.when) == [when(0), when(1_800), when(3_600)],
          "поливы с диска встают по времени")
    // Пустой диск и пустой журнал — без изменений.
    check(Twin.merge([], disk: []).log.isEmpty
          && Twin.merge([], disk: []).added.isEmpty,
          "пустые журналы — без изменений")

    // Семья: полив перенесли на другое время, а с сервера пришла старая
    // запись с тем же номером — она его не откатывает.
    var family = [Watering(plant: "А", when: when(7_200), id: "p1")]
    var book = Family.Book()
    var arrival = Family.Arrival()
    arrival.pours = [Watering(plant: "А", when: when(0), id: "p1")]
    var rooms: [Room] = []
    _ = Family.apply(arrival, to: &rooms, log: &family, book: &book,
                     me: "me", now: when(9_000))
    check(family.count == 1 && family[0].when == when(7_200),
          "старая запись с сервера не откатывает перенесённый полив")
}

if failed > 0 {
    print("\nне сошлось: \(failed)")
    exit(1)
}
print("\nвсё сошлось")
