import AppIntents
import SwiftUI
import UIKit

/// Корень приложения. Панель вкладок с отдельной капсулой поиска и её
/// анимации — системные, `TabView` с `Tab(role: .search)` в iOS 26.
struct RootView: View {
    /// Сад общий — см. `Garden.shared`: с ним говорит и Siri.
    @State private var garden = Garden.shared


    /// Не в окружении — см. `Settings`.
    private let settings = Settings.shared

    /// Не в окружении: замок нужен и корню, а до корня окружение не достаёт.
    private let lock = Lock.shared

    @Environment(\.scenePhase) private var phase
    /// Кто просил воды, пока нас не было («Уезжаю»): один раз спросим.
    @State private var homecoming: [Plant.ID]?
    /// Картинки для виджета: прежний проход отменяем, новый идёт вместо него.
    @State private var thumbs: Task<Void, Never>?
    @State private var reminderTask: Task<Void, Never>?

    /// Вкладка на экране: просьба извне открыть растение или сад в AR ведёт
    /// на главную, где бы ни были.
    @State private var pane = Pane.home

    private enum Pane: Hashable {
        case home, stats, add, profile, search
    }

    var body: some View {
        // Условия знакомства читаются в самом теле: изнутри привязки
        // SwiftUI мог бы не заметить, что вход доиграл.
        let _ = touring
        framed
        // Знакомство — один раз, когда вход доиграл и сад не заперт. Ушло
        // под замок — не пройдено: откроют сад, и оно начнётся снова.
        .fullScreenCover(isPresented: Binding(
            get: { touring },
            set: { if !$0, !locked { settings.toured = true } })) {
            TourView()
        }
        // Заперли — вход прячется под замком; открыли — отыгрывает заново.
        .onChange(of: lock.open) { _, open in
            if open {
                Launch.shared.replay()
                QuickActions.run()
            } else {
                Launch.shared.hide()
            }
        }
        // Наблюдатель касаний — тоже на окно, см. `Finger`.
        .onAppear {
            Finger.shared.watch()
        }
        // При первом появлении окна могло ещё не быть.
        .onChange(of: phase) { _, now in phaseChanged(now) }
        .alert(homecomingTitle, isPresented: homecomingShown) {
            Button(Lang.text("Полить всех")) {
                if let ids = homecoming { _ = garden.waterNeeded(ids) }
                homecoming = nil
                Task { await Notifier.replan() }
            }
            Button(Lang.text("Закрыть"), role: .cancel) { homecoming = nil }
        }
    }

    /// Окно до замка. Отдельно от `body`: одной цепочкой из сорока
    /// модификаторов компилятор не успевал вывести тип.
    private var framed: some View {
        TabView(selection: $pane) {
            Tab("Главная", systemImage: "house.fill", value: Pane.home) {
                HomeView().sproutUndo()
                    .environment(\.tabShown, pane == .home)
            }
            Tab("Статистика", systemImage: "chart.bar.fill", value: Pane.stats) {
                StatsView().sproutUndo()
                    .environment(\.tabShown, pane == .stats)
            }
            Tab("Добавить", systemImage: "plus.circle.fill", value: Pane.add) {
                AddView().sproutUndo()
                    .environment(\.tabShown, pane == .add)
            }
            Tab("Профиль", systemImage: "person.fill", value: Pane.profile) {
                ProfileView().sproutUndo()
                    .environment(\.tabShown, pane == .profile)
            }
            Tab(value: Pane.search, role: .search) {
                SearchView().sproutUndo()
                    .environment(\.tabShown, pane == .search)
            }
        }
        .onChange(of: Summon.shared.plant) { _, asked in
            if asked != nil { pane = .home }
        }
        .onChange(of: Summon.shared.garden) { _, asked in
            if asked { pane = .home }
        }
        .onChange(of: Summon.shared.add) { _, asked in
            guard asked else { return }
            pane = .add
            Summon.shared.add = false
        }
        .onChange(of: Summon.shared.home) { _, asked in
            guard asked else { return }
            pane = .home
            Summon.shared.home = false
        }
        // «Уезжаю» с иконки — лист поверх любой вкладки.
        .sheet(isPresented: Binding(
            get: { Summon.shared.trip },
            set: { Summon.shared.trip = $0 })) {
            TripView().environment(garden)
        }
        // Быстрые действия иконки: при запуске с нуля — как только корень
        // слушает.
        .task { QuickActions.run() }
        // Ссылка на растение — та же, что на NFC-метке, см. `PotTag`.
        // Снаружи она приходит, только если схема `sprout` объявлена в
        // Info.plist (README «NFC-метки на горшках»).
        .onOpenURL { url in
            guard let id = PotTag.plant(in: url), garden.plant(id: id) != nil
            else { return }
            Summon.shared.plant = id
        }
        // «Полить?» и сообщения после метки на горшке.
        .modifier(TagPrompt())
        // «Земля ещё влажная» — вопрос перед лишним поливом, см. `Overflow`.
        .wetPrompt()
        // «Удалить …? Журнал поливов тоже исчезнет» — см. `Bin.ask`.
        .modifier(TossPrompt())
        // «Посадить такое же» из каталога — на вкладку «Добавить».
        .onChange(of: Sowing.shared.specimen) { _, asked in
            if asked != nil { pane = .add }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        // Край прокрутки сверху — плавным градиентом размытия, как в iOS, а
        // не полосой с чертой под панелью. Снизу края нет: размытие под
        // панелью вкладок дёргалось при смене вкладок.
        .scrollEdgeEffectStyle(.soft, for: .top)
        .scrollEdgeEffectHidden(true, for: .bottom)
        .tint(Palette.accent)
        .environment(garden)
        .task { await runClock() }
        .task { await Launch.shared.run() }
        .task { Chime.warm() }
        .task { Power.shared.refresh() }
        // Состав сада сменился — пересказываем Siri клички.
        .onChange(of: garden.roster, initial: true) { _, _ in
            SproutShortcuts.updateAppShortcutParameters()
            // Картинки для виджета — тем же поводом: состав сада сменился.
            thumbs?.cancel()
            let rooms = garden.rooms
            thumbs = Task(priority: .utility) { await Thumbs.export(rooms) }
            // И свои модели для AR: мастерская отмечает собранные и
            // выбрасывает модели и сканы ушедших растений. Сама она ничего
            // не собирает — готовые модели видов лежат в приложении.
            let plants = rooms.flatMap(\.plants)
            Task(priority: .utility) { await Workshop.shared.tend(plants) }
        }
        // Награды — после каждого полива и смены состава сада. Поливы из
        // виджета и уведомления приходят с журналом при возвращении.
        .onChange(of: garden.log, initial: true) { review() }
        .onChange(of: garden.roster) { _, _ in review() }
        // Время года — при запуске, при возвращении (мог смениться месяц) и
        // когда его выключают в настройках.
        .onChange(of: settings.seasons, initial: true) { _, on in
            Season.settle(on: on)
        }
        // Погода — последняя снятая сразу, свежая — когда придёт.
        .task {
            Climate.settle(settings.climate, on: settings.weather)
            await Weatherman.shared.refresh()
            // И дождь на даче — там своя погода, см. `Dachnik`.
            await Dachnik.shared.refresh()
        }
        // Узор времени года — до первого кадра, чтобы всходы шли уже им.
        // Переключатель в настройках ставит его сам, с волной.
        .onAppear { Festive.shared.settle(on: settings.seasonalPattern) }
        // Тема — окну, а не `preferredColorScheme`: окно достаёт и до листа
        // настроек, и до заставки, а строку состояния оставляет экранам —
        // см. `WindowTheme`. Смена в настройках встаёт сразу.
        .onChange(of: settings.theme, initial: true) { WindowTheme.apply() }
        // Сперва заставка, плашка поверх неё: в макете плашка есть и на
        // приветственном экране.
        .overlay { welcome }
        .overlay(alignment: .top) { badge }
        // Подсказки экрана: панель вкладок под затемнением, как и всё
        // остальное, и нажатий не принимает. Пробный вариант.
        .overlay(alignment: .bottom) { hush }
        // Новая награда — поверх экранов, но под замком.
        .overlay { celebration }
        // Замок поверх всего: запертый сад не должен мелькнуть даже под
        // заставкой.
        .overlay { padlock }
    }

    /// Смена фазы сцены: вход, запирание, сохранение, напоминания.
    private func phaseChanged(_ now: ScenePhase) {
        if now == .active {
            Offer.shared.refresh()
            Finger.shared.watch()
            // Пока спали, сад мог полить виджет или кнопка в
            // уведомлении — а живые действия могли смахнуть.
            garden.reload()
            Task { await Live.shared.sync() }
            Season.settle(on: settings.seasons)
            Climate.settle(settings.climate, on: settings.weather)
            returned()
            Task { await Weatherman.shared.refresh() }
            Task { await Dachnik.shared.refresh() }
            // Датчики в горшках — свежие показания.
            Sensors.shared.poll()
            // Общий сад — что полили и поправили другие.
            Kinship.shared.wake()
            // Пока спали, могли включить энергосбережение.
            Power.shared.refresh()
            redress()
            Task { await lock.unlock() }
        } else {
            // Запираем на «неактивно», а не на «в фоне»: снимок для
            // переключателя программ делается раньше, и на нём остался бы
            // сад.
            lock.close()
            // Выгрузить приложение могут в любой момент.
            garden.save()
        }
        // Удалённое уходит насовсем только в фоне: на «неактивно»
        // попадают шторка, «Пункт управления» и Face ID. Календарь —
        // тогда же и уже без удалённого: план пишется заново целиком.
        if now == .background {
            // Отложенные побочные действия сохранения — сейчас, пока есть время.
            Afterwards.flush()
            // «Полить всех (n)» на иконке — по саду на этот миг.
            QuickActions.refresh(garden.rooms)
            Bin.shared.commit()
            if settings.calendar { CalendarSync.shared.sync(garden.rooms) }
        }
        remind(active: now == .active)
    }

    /// Заголовок «Пока вас не было» — отдельно: вложенные `Lang.format` прямо
    /// в `.alert` в конце длинной цепочки модификаторов компилятор не
    /// успевал вывести.
    private var homecomingTitle: String {
        let plants = Lang.format("%lld растений", homecoming?.count ?? 0)
        let asked = Lang.format("%@ просили воды", plants)
        return Lang.format("Пока вас не было: %@", asked)
    }

    private var homecomingShown: Binding<Bool> {
        Binding(get: { homecoming != nil },
                set: { if !$0 { homecoming = nil } })
    }

    /// Вернулись из «Уезжаю»: пауза кончилась — если недавно, скажем, кто
    /// сохнет. Паузу снимаем в любом случае.
    private func returned() {
        guard let pause = settings.pause, pause.trip, pause.until <= Date()
        else { return }
        settings.pause = nil
        guard Date().timeIntervalSince(pause.until) < 3 * 86_400 else { return }
        let thirsty = MoistureStatus.needsWater(in: garden.rooms).map(\.id)
        if !thirsty.isEmpty { homecoming = thirsty }
    }

    private func review() {
        Cabinet.shared.review(Trophies.of(garden.log, rooms: garden.rooms,
                                          since: garden.since))
        // Задания этой и прошлой недели: поливы из виджета и уведомлений
        // могли закрыть прошлую, пока приложение спало.
        let now = Date()
        let side = Season.side(region: Locale.current.region?.identifier)
        for moment in [now, now.addingTimeInterval(-7 * 86_400)] {
            let week = Week.of(moment, log: garden.log, rooms: garden.rooms,
                               now: now)
            let middle = week.start.addingTimeInterval(
                week.end.timeIntervalSince(week.start) / 2)
            let month = Calendar.current.component(.month, from: middle)
            QuestBook.shared.review(week,
                                    season: Season.stamp(middle, side: side),
                                    quarter: Season.quarter(month: month,
                                                            side: side))
        }
        QuestBook.shared.review(level: Gardener.of(
            log: garden.log, quests: QuestBook.shared.done,
            medals: Cabinet.shared.total).level)
    }

    /// По одной: следующая — после «Отлично». Не под заставкой и не поверх
    /// знакомства.
    @ViewBuilder
    private var celebration: some View {
        if Launch.shared.step >= Launch.last, settings.toured {
            if let rank = Cabinet.shared.fresh.first {
                Celebration(rank: rank) {
                    withAnimation(Motion.leave) { Cabinet.shared.shown(rank) }
                }
                .id(rank)
                .transition(.opacity)
            } else if let level = QuestBook.shared.fresh {
                // Новый уровень — после медалей: они и дали часть опыта.
                LevelUp(level: level) {
                    withAnimation(Motion.leave) { QuestBook.shared.shown() }
                }
                .id(level)
                .transition(.opacity)
            }
        }
    }

    private var touring: Bool {
        !settings.toured && Launch.shared.step >= Launch.last && !locked
    }

    private var locked: Bool { lock.on && !lock.open }

    /// Пока спали, мог наступить декабрь или Новый год: узор меняется
    /// волной сверху вниз, как в настройках.
    private func redress() {
        let chosen = settings.chosen
        guard let before = Festive.shared.settle(on: settings.seasonalPattern),
              Launch.shared.step >= Launch.last
        else { return }
        let after = Festive.shared.motif.dress(chosen)
        guard before.dress(chosen) != after else { return }
        Launch.shared.reshape(from: before.dress(chosen), to: after,
                              front: .sweep(Double.pi / 2))
    }

    /// Напоминание ставится при уходе с экрана и снимается при возвращении:
    /// пока на сад смотрят, оно было бы шумом. Слепок комнат снимается здесь,
    /// на главной очереди.
    private func remind(active: Bool) {
        // Дача — своим уведомлением, по приезде: оно не снимается, пока на
        // сад смотрят, и ставится заново, только если поменялось.
        let whole = garden.rooms
        reminderTask?.cancel()
        if !settings.reminders || active { Notifier.clear() }
        reminderTask = Task {
            guard !Task.isCancelled else { return }
            await Dachnik.shared.post(whole)
            guard !Task.isCancelled, settings.reminders, !active else { return }
            // Дачные комнаты исключаем только после подтверждения геозоны.
            await Notifier.schedule(in: Dachnik.shared.reminded(whole))
        }
    }

    /// Раз в секунду: даже у самого быстрого растения процент меняется за
    /// полторы.
    private func runClock() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(1))
            // На входе сад не сдвигаем: пересчёт главной раз в секунду толкал
            // волну карточек. Время не теряется — следующий тик досчитает.
            guard Launch.shared.step >= Launch.last else { continue }
            garden.advance()
        }
    }

    /// Полоса над панелью вкладок, пока идут подсказки экрана над ней: тот же
    /// чёрный, что у затемнения, и глухая к нажатиям. Сверху — плавным краем:
    /// экран под ней уже затемнён, ступени быть не должно. Высота та же, что
    /// у запаса пузыря (`Metrics.coachFloor`), поэтому пузыря она не касается.
    @ViewBuilder
    private var hush: some View {
        if Coach.shared.walk?.beneathBar == true {
            VStack(spacing: 0) {
                LinearGradient(
                    colors: [Color.clear, Color.black.opacity(Coach.dim)],
                    startPoint: .top, endPoint: .bottom)
                    .frame(height: 16)
                    .allowsHitTesting(false)
                Color.black.opacity(Coach.dim)
                    .contentShape(Rectangle())
                    .onTapGesture {}
            }
            .frame(height: Metrics.coachFloor)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea()
            .accessibilityHidden(true)
            .transition(.opacity)
        }
    }

    @ViewBuilder
    private var padlock: some View {
        if lock.on, !lock.open {
            LockView()
                .transition(.opacity)
        }
    }

    /// Под замком заставки нет: она появится и сыграет после ключа.
    @ViewBuilder
    private var welcome: some View {
        if Launch.shared.greeting, !locked {
            // Нажатия забирает себе, иначе сквозь заставку можно ткнуть в
            // карточку.
            Splash(owner: garden.owner)
                .transition(.opacity)
        }
    }

    /// Плашка с логотипом — общая для всех вкладок, от верха самого экрана,
    /// поэтому в корне. Без прыжка на волне: это знак приложения, а не
    /// элемент экрана.
    private var badge: some View {
        SproutBadge()
            .padding(.top, Metrics.badgeTop)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .ignoresSafeArea()
            .allowsHitTesting(false)
    }
}
