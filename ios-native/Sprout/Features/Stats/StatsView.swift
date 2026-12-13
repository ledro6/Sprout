import Charts
import Combine
import SwiftUI

/// Куда ведёт статистика: растение в статистике, планетарий, экран растения.
enum StatsRoute: Hashable {
    case book(Plant.ID)
    case orrery
    case plant(Plant.ID)
}

/// Статистика сверху вниз: период, сад сейчас, планетарий, итог, поливы по
/// дням, точность, привычки, прогноз, комнаты и растения. Считает
/// `Almanac`, экран только показывает.
struct StatsView: View {
    @Environment(Garden.self) private var garden
    @Environment(\.scenePhase) private var phase

    private let settings = Settings.shared

    @State private var period: Almanac.Period = .week

    /// Итог — в состоянии, а не в теле: сад сохнет раз в секунду, и графики
    /// перерисовывались бы ежесекундно, срывая выбранный столбик.
    @State private var book = Almanac()

    @State private var path: [StatsRoute] = []

    @State private var pickedBar: Date?
    /// Дробью: ось прогноза числовая, и выбор приходит точкой на ней.
    @State private var pickedDay: Double?
    /// Выбранный день календаря.
    @State private var pickedCell: Date?

    @State private var board: Board = .most

    /// «Итоги года» открыты — во весь экран, поверх вкладок.
    @State private var recapping = false

    /// Где «Итоги года»: сверху в сезон, внизу при долгом журнале, —
    /// пересчитывается с итогом, см. `recount`.
    @State private var recapPlace: Recap.Place = .hidden

    /// «Самые сухие» раскрыты целиком.
    @State private var allThirsty = false

    /// «Выбрать»: блоки складываются в список, их можно перетаскивать и
    /// убирать.
    @State private var choosing = false

    /// Строку списка тянут: какую, насколько от её места и через сколько
    /// мест она уже прошла, — см. `carry`.
    @State private var lifted: StatsBlock?
    @State private var travel: CGFloat = 0
    @State private var crossed: CGFloat = 0
    @State private var rowHeights: [StatsBlock: CGFloat] = [:]

    /// Блок и его строка в списке выбора — одно целое: карточка
    /// складывается в строку и разворачивается обратно.
    @Namespace private var fold

    /// Список растений: кого поливают чаще, кого реже, кто суше всех.
    enum Board: String, CaseIterable, Identifiable {
        case most, least, driest

        var id: String { rawValue }

        var title: String {
            switch self {
            case .most: Lang.text("Чаще всех")
            case .least: Lang.text("Реже всех")
            case .driest: Lang.text("Суше всех")
            }
        }
    }

    /// Подписи осей для VoiceOver — ключами каталога.
    private static let dayAxis = LocalizedStringKey(Lang.key("День"))
    private static let countAxis = LocalizedStringKey(Lang.key("Поливов"))
    private static let levelAxis = LocalizedStringKey(Lang.key("Вода в земле"))
    private static let averageAxis = LocalizedStringKey(Lang.key("В среднем"))

    private let calendar = Calendar.current

    /// Итоги — за нынешний год, а в январе — за прошедший.
    private var year: Int { Recap.year(for: Date(), calendar: calendar) }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        SproutHead("Статистика",
                                   choosing: blank ? nil : choosingBinding)
                        VStack(alignment: .leading,
                               spacing: Metrics.groupGap) {
                            if blank {
                                if recapPlace == .banner { recapTeaser }
                                self.blankGroup
                            } else {
                                picker.hintSpot(.statsPeriod)
                                if choosing {
                                    Text("Тяните за полоски справа, чтобы поменять порядок, «−» — убрать.")
                                        .font(Typography.settingNote)
                                        .foregroundStyle(Palette.secondaryText)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .padding(.leading, 6)
                                        .transition(.blurReplace)
                                }
                                let shown = settings.statsShown
                                // Один список на оба вида: ячейки с теми же id.
                                // В «Выбрать» карточка складывается в строку
                                // на месте, а не сменяется другим деревом.
                                VStack(alignment: .leading, spacing: listGap) {
                                    if !choosing, recapPlace == .banner {
                                        recapTeaser
                                    }
                                    ForEach(shown, id: \.self) { block in
                                        cell(block)
                                            .matchedGeometryEffect(
                                                id: block, in: fold)
                                    }
                                    if !choosing, recapPlace == .footer {
                                        recapTeaser
                                    }
                                }
                                if shown.isEmpty && !choosing {
                                    Text("Все блоки убраны — нажмите «Выбрать», чтобы вернуть.")
                                        .font(Typography.settingNote)
                                        .foregroundStyle(Palette.secondaryText)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .padding(.leading, 6)
                                }
                                if choosing
                                    && settings.statsHidden.contains(where: \.listed) {
                                    hiddenGroup
                                        .transition(.blurReplace)
                                }
                            }
                        }
                        // Соседи раздвигаются пружиной; вход и выход из
                        // «Выбрать» — через `choosingBinding`, одной анимацией.
                        .animation(.snappy, value: settings.statsShown)
                        .padding(.horizontal, Metrics.contentMargin)
                        .padding(.top, 8)
                        .padding(.bottom, Metrics.barGap)
                    }
                    .frame(maxWidth: Metrics.readingWidth)
                }
                // Вход во вкладку — плавно; фон стоит.
                .modifier(TabEntrance())
                .background { SproutBackground() }
                .sproutSoftTop()
                .toolbar(.hidden, for: .navigationBar)
                .walk(.stats, scroll: reader)
                .navigationDestination(for: StatsRoute.self) { route in
                    switch route {
                    case .book(let id): PlantBookView(plantID: id,
                                                      period: period)
                    case .orrery: OrreryView()
                    case .plant(let id): PlantView(plantID: id)
                    }
                }
            }
        }
        .onAppear { recount() }
        .fullScreenCover(isPresented: $recapping) {
            RecapView(recap: Recap.of(garden.log, rooms: garden.rooms,
                                      awards: Cabinet.shared.dated,
                                      year: year))
        }
        .onChange(of: garden.log) {
            withAnimation(Motion.number) { recount() }
        }
        .onChange(of: garden.roster) { recount() }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            recount()
        }
        .onChange(of: period) {
            pickedBar = nil
            withAnimation(Motion.number) { recount() }
            Feel.pick()
        }
        // Приложение могло простоять открытым через полночь.
        .onChange(of: phase) { _, now in
            if now == .active { recount() }
        }
        // Сад сохнет — «сейчас» и прогноз живые, но не ежесекундно. По
        // таймеру — только живое и только если сдвинулось: полный пересчёт
        // перерисовывал все графики и дёргал экран.
        .task(id: phase) {
            guard phase == .active else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                guard !Task.isCancelled else { return }
                refresh()
            }
        }
    }

    private func recount() {
        book = Almanac.of(garden.log, rooms: garden.rooms, period: period,
                          since: garden.since)
        recapPlace = Recap.place(garden.log, calendar: calendar)
    }

    /// «Итоги года» — не блок списка: баннер сверху с 1 декабря по 15
    /// января, в остальное время — внизу и только при 90 днях журнала.
    private var recapTeaser: some View {
        Button { recapping = true } label: { RecapTeaser(year: year) }
            .buttonStyle(.plain)
            .sproutRide()
    }

    private func refresh() {
        let fresh = book.live(garden.rooms)
        if fresh.now != book.now { book.now = fresh.now }
        if fresh.ahead != book.ahead { book.ahead = fresh.ahead }
        if fresh.plants != book.plants { book.plants = fresh.plants }
    }

    /// Цвет волны, а не узора: столбики считают поливы.
    private var colour: Color { Palette.swatch(settings.waveColour) }

    // MARK: - Пусто

    /// Пустой сад — показывать нечего и выбирать тоже.
    private var blank: Bool { book.plants.isEmpty && book.total == 0 }

    // MARK: - Выбор блоков

    /// «Выбрать» меняет режим одной анимацией `.smooth`: кнопка в шапке
    /// переключает значение через эту привязку, и вложенный `withAnimation`
    /// перебивает её пружину. Без второй анимации поверх — иначе экран дёргался.
    private var choosingBinding: Binding<Bool> {
        Binding(
            get: { choosing },
            set: { value in withAnimation(.smooth) { choosing = value } })
    }

    /// Отступ списка: в выборе строки плотнее, чем карточки.
    private var listGap: CGFloat {
        choosing ? Metrics.statRowGap : Metrics.groupGap
    }

    /// Ячейка блока: карточка, а в «Выбрать» — строка с тем же id.
    @ViewBuilder
    private func cell(_ block: StatsBlock) -> some View {
        if choosing { row(block) } else { content(block) }
    }

    /// Блок в выборе — строкой: «−» убирает, за полоски справа тянут.
    private func row(_ block: StatsBlock) -> some View {
        let title = Text(block.title)
            .font(Typography.settingRow)
            .foregroundStyle(Palette.ink)
        return HStack(spacing: 8) {
            Button {
                withAnimation(Motion.arrange) { settings.hide(block) }
                Feel.toss()
            } label: {
                Image(systemName: "minus.circle.fill")
                    .font(Typography.navTitle)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, Palette.alarm)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(Lang.format("Убрать «%@»", block.title))
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    Image(systemName: block.icon)
                        .font(Typography.settingRow)
                        .foregroundStyle(Palette.accent)
                        .accessibilityHidden(true)
                    title
                }
                .fixedSize()
                title.fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 6)
            Image(systemName: "line.3.horizontal")
                .font(Typography.settingRow)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(Palette.secondaryText)
                .frame(width: 48, height: Metrics.statRow)
                .contentShape(Rectangle())
                .gesture(carry(block))
                .accessibilityHidden(true)
        }
        .padding(.leading, 8)
        .frame(minHeight: Metrics.statRow)
        .onGeometryChange(for: CGFloat.self) { $0.size.height }
            action: { rowHeights[block] = $0 }
        .sproutPlate(in: RoundedRectangle(cornerRadius: Metrics.statRow / 2,
                                          style: .continuous))
        .scaleEffect(lifted == block ? 1.03 : 1)
        .shadow(color: .black.opacity(lifted == block ? 0.16 : 0),
                radius: 12, y: 5)
        .offset(y: lifted == block ? travel : 0)
        .zIndex(lifted == block ? 1 : 0)
        // Тащимая строка встаёт на новое место без анимации: смещение
        // сдвигается на то же место обратно, и под пальцем она стоит; соседи
        // расступаются плавно.
        .transaction { change in
            if lifted == block { change.animation = nil }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text("Выше")) { step(block, by: -1) }
        .accessibilityAction(named: Text("Ниже")) { step(block, by: 1) }
    }

    /// Тянут строку за полоски — она едет под пальцем и меняется местами с
    /// соседом, как только минует его середину, как в списках iOS.
    private func carry(_ block: StatsBlock) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                if lifted != block {
                    withAnimation(Motion.pill) { lifted = block }
                    crossed = 0
                    Feel.pick()
                }
                var shift = value.translation.height - crossed
                let shown = settings.statsShown
                if let at = shown.firstIndex(of: block) {
                    // Соседи едут через `.animation(.snappy, value:)` списка;
                    // сама тащимая строка без анимации — см. `row`.
                    let direction: CGFloat = shift > 0 ? 1 : -1
                    let other = at + Int(direction)
                    if shown.indices.contains(other) {
                        let neighbor = shown[other]
                        let pitch = (rowHeights[neighbor] ?? Metrics.statRow)
                            + Metrics.statRowGap
                        if abs(shift) > pitch / 2 {
                            settings.swap(block, with: neighbor)
                            crossed += direction * pitch
                            shift -= direction * pitch
                            Feel.pick()
                        }
                    }
                }
                travel = shift
            }
            .onEnded { _ in
                withAnimation(Motion.arrange) {
                    lifted = nil
                    travel = 0
                }
                crossed = 0
            }
    }

    /// Для VoiceOver — на место выше или ниже.
    private func step(_ block: StatsBlock, by offset: Int) {
        let shown = settings.statsShown
        guard let at = shown.firstIndex(of: block),
              shown.indices.contains(at + offset) else { return }
        withAnimation(Motion.arrange) {
            settings.swap(block, with: shown[at + offset])
        }
    }

    /// Блок как он есть. Пустые — без данных — не показываются вовсе.
    @ViewBuilder
    private func content(_ block: StatsBlock) -> some View {
        switch block {
        case .now:
            now.hintSpot(.statsNow)
        case .recap:
            // Не в списке — см. `recapTeaser`.
            EmptyView()
        case .orrery:
            NavigationLink(value: StatsRoute.orrery) { OrreryTeaser() }
                .buttonStyle(.plain)
                .sproutRide()
                .hintSpot(.statsOrrery)
        case .summary:
            summary.hintSpot(.statsSum)
        case .waterings:
            waterings
        case .aim:
            aim.hintSpot(.statsAim)
        case .habits:
            habits
        case .calendar:
            calendarGroup.hintSpot(.statsCalendar)
        case .records:
            if book.records.total > 0 { recordsGroup }
        case .forecast:
            forecast.hintSpot(.statsAhead)
        case .rooms:
            if !rooms.isEmpty { roomsGroup }
        case .plants:
            if !book.plants.isEmpty { plantsGroup.hintSpot(.statsPlants) }
        }
    }

    /// Скрытые — строками с «+»: вернуть на место, в конец.
    private var hiddenGroup: some View {
        SproutGroup("Скрытые") {
            ForEach(StatsBlock.allCases.filter {
                $0.listed && settings.statsHidden.contains($0)
            }) {
                block in
                Button {
                    withAnimation(Motion.arrange) { settings.show(block) }
                    Feel.pick()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: block.icon)
                            .font(Typography.settingRow)
                            .foregroundStyle(Palette.accent)
                            .frame(width: 24)
                        Text(block.title)
                            .font(Typography.settingRow)
                            .foregroundStyle(Palette.ink)
                        Spacer(minLength: 8)
                        Image(systemName: "plus.circle.fill")
                            .font(Typography.navTitle)
                            .foregroundStyle(Palette.accent)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Lang.format("Вернуть «%@»", block.title))
            }
        }
    }

    private var blankGroup: some View {
        VStack(spacing: 14) {
            Image(systemName: "chart.bar.xaxis")
                .font(.system(size: 30, weight: .regular))
                .foregroundStyle(.tertiary)
            Text("В саду пока пусто. Посадите первое растение во вкладке «Добавить» — и здесь появятся цифры.")
                .font(Typography.settingNote)
                .foregroundStyle(Palette.secondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 28)
        .padding(.vertical, 40)
        .sproutPlate(in: RoundedRectangle(cornerRadius: Metrics.cardRadius,
                                          style: .continuous))
        .sproutRide()
    }

    // MARK: - Период

    private var picker: some View {
        Picker("Период", selection: $period) {
            ForEach(Almanac.Period.allCases) { period in
                Text(period.title).tag(period)
            }
        }
        .pickerStyle(.segmented)
        .sproutRide()
    }

    // MARK: - Сейчас

    private var now: some View {
        let state = book.now
        return SproutGroup("Сад сегодня") {
            Text("Состояние сада")
                .font(Typography.settingNote)
                .foregroundStyle(Palette.secondaryText)
            HStack(spacing: 18) {
                ThirstRing(state) {
                    VStack(spacing: 0) {
                        Text(Stats.percent(state.content))
                            .font(Typography.figure)
                            .foregroundStyle(Palette.ink)
                            .contentTransition(.numericText())
                        Text("В порядке")
                            .font(Typography.figureCaption)
                            .foregroundStyle(Palette.secondaryText)
                    }
                }
                .frame(width: Metrics.statRingSize,
                       height: Metrics.statRingSize)
                VStack(alignment: .leading, spacing: 10) {
                    legend(Palette.secondaryText, state.calm,
                           Lang.text("В порядке"))
                    legend(Palette.warn, state.warn, Lang.text("Скоро пить"))
                    legend(Palette.alarm, state.alarm, Lang.text("Сухо"))
                }
            }
            if !state.thirsty.isEmpty {
                thirsty(state.thirsty)
            }
            if let average = state.average {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(nowLine(average: average, driest: state.driest))
                        .font(Typography.settingNote)
                        .foregroundStyle(Palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.numericText())
                    TermHint(.moisture)
                }
            }
        }
        .sproutRide()
    }

    /// «Самые сухие»: пять строк — имя, статус словом движка и процент, —
    /// остальные по «Показать все».
    private func thirsty(_ lines: [Almanac.Now.Thirsty]) -> some View {
        let short = Almanac.Now.shortList
        let shown = allThirsty ? lines : Array(lines.prefix(short))
        return VStack(alignment: .leading, spacing: 10) {
            Text("Самые сухие")
                .font(Typography.settingNote.weight(.semibold))
                .foregroundStyle(Palette.secondaryText)
            ForEach(shown) { line in
                NavigationLink(value: StatsRoute.plant(line.id)) {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(line.name)
                                .font(Typography.settingRow)
                                .foregroundStyle(Palette.ink)
                                .dataLines()
                            StatusLabel(status: line.status)
                                .font(Typography.figureCaption)
                                .foregroundStyle(Palette.secondaryText)
                            if let plant = garden.plant(id: line.id) {
                                Text(SoilNote.reason(for: plant, log: garden.log))
                                    .font(Typography.figureCaption)
                                    .foregroundStyle(Palette.secondaryText)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Spacer(minLength: 8)
                        Text(MoistureStatus.percent(line.moisture,
                                                    estimated: line.estimated))
                            .font(Typography.detail)
                            .foregroundStyle(Palette.ink)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
            }
            if lines.count > short {
                Button(allThirsty ? Lang.text("Свернуть")
                       : Lang.format("Показать все (%lld)", lines.count)) {
                    withAnimation(Motion.enter) { allThirsty.toggle() }
                }
                .buttonStyle(.glass)
                .font(Typography.settingNote)
            }
        }
        .animation(Motion.enter, value: allThirsty)
    }

    private func nowLine(average: Double, driest: String?) -> String {
        let line = Lang.format("Средняя влажность — %@.",
                               Stats.percent(average))
        guard let driest else { return line }
        return line + " " + Lang.format("Суше всех — %@.", driest)
    }

    private func legend(_ color: Color, _ count: Int,
                        _ title: String) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(color)
                .frame(width: 10, height: 10)
            Text(title)
                .font(Typography.settingRow)
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            Text(count.formatted())
                .font(Typography.detail)
                .foregroundStyle(Palette.ink)
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Итог

    /// Сеткой, а не в строку: в строке из четырёх длинный ярлык ломается уже
    /// при обычном размере текста.
    private var summary: some View {
        SproutGroup("Главное за период") {
            Grid(alignment: .leading, horizontalSpacing: 12,
                 verticalSpacing: 18) {
                GridRow {
                    StatTile(value: book.total.formatted(),
                             caption: "Поливов",
                             note: changeNote, tone: changeTone,
                             icon: changeIcon)
                    StatTile(value: Lang.format("%1$lld из %2$lld",
                                                book.active, book.length),
                             caption: "Дней с поливом")
                }
                GridRow {
                    StatTile(value: book.streak.formatted(),
                             caption: "Дней подряд",
                             note: book.best > 0
                                 ? Lang.format("рекорд — %lld", book.best)
                                 : nil)
                    StatTile(value: book.aim.known > 0
                                 ? Stats.percent(book.aim.share(.onTime))
                                 : "—",
                             caption: "В срок")
                }
            }
        }
        .sproutRide()
    }

    private var changeNote: String? {
        guard let change = book.change else { return nil }
        guard change != 0 else { return Lang.text("как в прошлый раз") }
        return Lang.format("%@ к прошлому периоду",
                           change > 0 ? "+\(change)" : "−\(-change)")
    }

    private var changeTone: Color? {
        guard let change = book.change, change != 0 else { return nil }
        return change > 0 ? Palette.green : Palette.warn
    }

    private var changeIcon: String? {
        guard let change = book.change, change != 0 else { return nil }
        return change > 0 ? "arrow.up.right" : "arrow.down.right"
    }

    // MARK: - Поливы по дням

    private var unit: Calendar.Component { book.byMonth ? .month : .day }

    private var waterings: some View {
        SproutGroup("Поливы") {
            VStack(alignment: .leading, spacing: 12) {
                Text(barCaption)
                    .font(Typography.settingNote)
                    .foregroundStyle(Palette.secondaryText)
                    .contentTransition(.numericText())
                    .animation(Motion.number, value: pickedBar)
                if book.total == 0 {
                    Text("За этот период поливов не было.")
                        .font(Typography.settingRow)
                        .foregroundStyle(Palette.ink)
                        .transition(.blurReplace)
                } else {
                    bars
                        .transition(.blurReplace)
                }
            }
        }
        .sproutRide()
    }

    /// Выбор приходит точкой на оси времени, столбик стоит за сутки или
    /// месяц — сводим к нему.
    private var chosenBar: Almanac.Bar? {
        guard let pickedBar else { return nil }
        return book.bars.first {
            calendar.isDate($0.start, equalTo: pickedBar, toGranularity: unit)
        }
    }

    private var average: Double {
        Double(book.total) / Double(max(book.bars.count, 1))
    }

    private var barCaption: String {
        if let bar = chosenBar {
            let date = book.byMonth
                ? bar.start.formatted(.dateTime.month(.wide).year())
                : bar.start.formatted(.dateTime.day().month(.wide))
            return bar.count == 0 ? Lang.format("%@ — без поливов", date)
                : Lang.format("%1$@ — %2$@", date,
                              Lang.format("%lld поливов", bar.count))
        }
        let figure = Lang.decimal(average)
        return book.byMonth ? Lang.format("В среднем %@ в месяц", figure)
            : Lang.format("В среднем %@ в день", figure)
    }

    private var bars: some View {
        Chart {
            ForEach(book.bars) { bar in
                BarMark(x: .value(Self.dayAxis, bar.start, unit: unit),
                        y: .value(Self.countAxis, bar.count))
                    .foregroundStyle(colour.opacity(
                        chosenBar == nil || chosenBar == bar ? 1 : 0.3))
                    .cornerRadius(4, style: .continuous)
            }
            if average > 0 {
                RuleMark(y: .value(Self.averageAxis, average))
                    .foregroundStyle(Palette.ink.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
        }
        // От нуля: обрезанная снизу ось раздувает разницу между днями.
        .chartYScale(domain: 0 ... book.tallest + 1)
        .chartYAxis {
            AxisMarks(position: .leading,
                      values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine().foregroundStyle(Palette.ink.opacity(0.08))
                AxisValueLabel()
            }
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: strideUnit, count: strideCount)) { value in
                AxisValueLabel {
                    Text(value.as(Date.self).map(mark) ?? "")
                }
            }
        }
        .chartXSelection(value: $pickedBar)
        // Выбрали столбик — только тихий щелчок: смотрят, а не поливают.
        .onChange(of: chosenBar?.start) { _, day in
            if day != nil { Feel.pick() }
        }
        .frame(height: Metrics.chartHeight)
    }

    /// Неделя — каждый день буквой, месяц — раз в неделю числом, год —
    /// каждый месяц; долгое «всё время» — пореже.
    private var strideUnit: Calendar.Component { book.byMonth ? .month : .day }

    private var strideCount: Int {
        if book.byMonth { return max(1, book.bars.count / 6) }
        return book.period == .week ? 1 : 7
    }

    private func mark(_ date: Date) -> String {
        if book.byMonth {
            return book.bars.count > 12
                ? date.formatted(.dateTime.month(.abbreviated).year(.twoDigits))
                : date.formatted(.dateTime.month(.narrow))
        }
        return book.period == .week
            ? date.formatted(.dateTime.weekday(.narrow))
            : date.formatted(.dateTime.day().month(.abbreviated))
    }

    // MARK: - Точность

    private var aim: some View {
        SproutGroup("Полив вовремя") {
            if let typical = book.aim.typical {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(Lang.format("Обычно — при %@ воды в земле",
                                         Stats.percent(typical)))
                            .font(Typography.detail)
                            .foregroundStyle(Palette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        TermHint(.accuracy)
                    }
                    Text(Stats.verdict(Almanac.Aim.zone(typical)))
                        .font(Typography.settingNote)
                        .foregroundStyle(Palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                histogram(typical: typical)
                ZoneBar(aim: book.aim)
                ForEach(Almanac.Aim.Zone.allCases) { zone in
                    ZoneRow(zone: zone, aim: book.aim)
                }
            } else {
                Text("Полейте растение — и здесь появится, сколько воды было в земле в этот миг.")
                    .font(Typography.settingNote)
                    .foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .sproutRide()
    }

    /// Корзины по десять процентов, цветом зоны; черта — обычный остаток.
    private func histogram(typical: Double) -> some View {
        Chart {
            ForEach(Array(book.aim.bins.enumerated()), id: \.offset) { item in
                let zone = Almanac.Aim.zone((Double(item.offset) + 0.5) / 10)
                BarMark(xStart: .value(Self.levelAxis,
                                       Double(item.offset * 10) + 0.8),
                        xEnd: .value(Self.levelAxis,
                                     Double(item.offset * 10 + 10) - 0.8),
                        y: .value(Self.countAxis, item.element))
                    .foregroundStyle(Palette.zone(zone))
                    .cornerRadius(3, style: .continuous)
            }
            RuleMark(x: .value(Self.levelAxis, typical * 100))
                .foregroundStyle(Palette.secondaryText)
                .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
        }
        .chartXScale(domain: 0.0 ... 100.0)
        .chartXAxis {
            AxisMarks(values: [0.0, 20.0, 40.0, 60.0, 80.0, 100.0]) { value in
                AxisGridLine().foregroundStyle(Palette.ink.opacity(0.08))
                AxisValueLabel {
                    Text(Stats.percent((value.as(Double.self) ?? 0) / 100))
                }
            }
        }
        .chartYAxis(.hidden)
        .frame(height: 110)
    }

    // MARK: - Привычки

    private var habits: some View {
        SproutGroup("Когда вы поливаете") {
            if book.total == 0 {
                Text("Когда появятся поливы, здесь будет видно, в какие часы и дни вы поливаете.")
                    .font(Typography.settingNote)
                    .foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(spacing: 16) {
                    HourClock(hours: book.hours)
                        .frame(width: Metrics.hourClock,
                               height: Metrics.hourClock)
                    VStack(alignment: .leading, spacing: 16) {
                        StatTile(value: book.peakHour.map { Stats.hour($0) }
                                     ?? "—",
                                 caption: "Любимый час")
                        StatTile(value: book.peakDay?.name ?? "—",
                                 caption: "Любимый день")
                    }
                }
                WeekBars(days: book.weekdays)
            }
        }
        .sproutRide()
    }

    // MARK: - Календарь и рекорды

    private var cellCaption: String {
        guard let pickedCell,
              let cell = book.cells.first(where: { $0.day == pickedCell })
        else {
            return Lang.text("Квадрат — день: чем гуще цвет, тем больше поливов.")
        }
        let day = cell.day.formatted(.dateTime.day().month(.wide))
        return Lang.format("%1$@: %2$@", day,
                           Lang.format("%lld поливов", cell.count))
    }

    private var calendarGroup: some View {
        SproutGroup("Календарь поливов") {
            Text(cellCaption)
                .font(Typography.settingNote)
                .foregroundStyle(Palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.numericText())
                .animation(Motion.number, value: pickedCell)
            WateringCalendar(cells: book.cells, colour: colour,
                             picked: $pickedCell)
        }
        .sproutRide()
    }

    private var recordsGroup: some View {
        let records = book.records
        return SproutGroup("Рекорды") {
            Grid(alignment: .leading, horizontalSpacing: 12,
                 verticalSpacing: 18) {
                GridRow {
                    StatTile(value: records.busiest?.count.formatted() ?? "—",
                             caption: "Больше всего за день",
                             note: records.busiest.map {
                                 $0.day.formatted(.dateTime.day().month(.wide)
                                     .year())
                             })
                    StatTile(value: Lang.format("%lld дней", records.longest),
                             caption: "Рекорд дней подряд")
                }
                GridRow {
                    StatTile(value: records.earliest.map { Stats.time($0) }
                                 ?? "—",
                             caption: "Самый ранний полив")
                    StatTile(value: records.latest.map { Stats.time($0) }
                                 ?? "—",
                             caption: "Самый поздний полив")
                }
            }
        }
        .sproutRide()
    }

    // MARK: - Прогноз

    private var chosenDay: Almanac.Ahead? {
        guard let pickedDay else { return nil }
        let offset = Int(pickedDay.rounded())
        return book.ahead.first { $0.offset == offset }
    }

    private var aheadCaption: String {
        if let day = chosenDay {
            return Lang.format("%1$@: %2$@", Stats.day(day.offset),
                               day.count == 0 ? Lang.text("никто не ждёт")
                                   : Stats.names(day.names))
        }
        let today = book.ahead.first?.count ?? 0
        return Lang.format("Сегодня ждут воды: %@",
                           Lang.format("%lld растений", today))
    }

    private var forecast: some View {
        SproutGroup("Ближайшие поливы") {
            VStack(alignment: .leading, spacing: 12) {
                Text(aheadCaption)
                    .font(Typography.settingNote)
                    .foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.numericText())
                    .animation(Motion.number, value: chosenDay?.offset)
                Chart(book.ahead) { day in
                    BarMark(xStart: .value(Self.dayAxis,
                                           Double(day.offset) - 0.36),
                            xEnd: .value(Self.dayAxis,
                                         Double(day.offset) + 0.36),
                            y: .value(Self.countAxis, day.count))
                        .foregroundStyle(Palette.water.opacity(
                            chosenDay == nil || chosenDay?.offset == day.offset
                                ? 1 : 0.3))
                        .cornerRadius(4, style: .continuous)
                }
                .chartXScale(domain: -0.5 ... Double(Almanac.horizon) - 0.5)
                .chartXSelection(value: $pickedDay)
                .chartXAxis {
                    AxisMarks(values: [0.0, 7.0,
                                       Double(Almanac.horizon - 1)]) { value in
                        AxisValueLabel(anchor: .top) {
                            Text(dayMark(Int((value.as(Double.self) ?? 0)
                                                .rounded())))
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading,
                              values: .automatic(desiredCount: 3)) { _ in
                        AxisGridLine().foregroundStyle(Palette.ink.opacity(0.08))
                        AxisValueLabel()
                    }
                }
                .frame(height: 140)
                .onChange(of: chosenDay?.offset) { _, day in
                    if day != nil { Feel.pick() }
                }
            }
        }
        .sproutRide()
    }

    private func dayMark(_ offset: Int) -> String {
        switch offset {
        case 0: Lang.text("Сегодня")
        default: "+\(offset)"
        }
    }

    // MARK: - Комнаты

    /// Суше всех — первой: её и надо увидеть.
    private var rooms: [Almanac.RoomLine] {
        book.rooms.filter { $0.plants > 0 }
            .sorted { ($0.moisture ?? 1) < ($1.moisture ?? 1) }
    }

    private var roomsGroup: some View {
        SproutGroup("Комнаты") {
            ForEach(Array(rooms.enumerated()), id: \.element.id) { item in
                if item.offset > 0 { SproutDivider() }
                room(item.element, driest: item.offset == 0 && rooms.count > 1)
            }
        }
        .sproutRide()
    }

    private func room(_ room: Almanac.RoomLine, driest: Bool) -> some View {
        let level = room.moisture ?? 0
        let details = [Lang.format("%lld растений", room.plants),
                       Lang.format("%lld поливов", room.waterings)]
            + (room.onTime.map { [Lang.format("в срок %@",
                                              Stats.percent($0))] } ?? [])
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(room.name)
                    .font(Typography.settingRow)
                    .foregroundStyle(Palette.ink)
                    .dataLines()
                if driest {
                    Text("Суше всех")
                        .font(Typography.figureCaption.weight(.semibold))
                        .foregroundStyle(Palette.alarm)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Palette.alarm.opacity(0.14)))
                }
                Spacer(minLength: 8)
                Text(Stats.percent(level))
                    .font(Typography.detail)
                    .foregroundStyle(Palette.level(level))
                    .contentTransition(.numericText())
            }
            Capsule()
                .fill(Palette.ink.opacity(0.08))
                .frame(height: 8)
                .overlay(alignment: .leading) {
                    GeometryReader { geometry in
                        Capsule()
                            .fill(Palette.level(level))
                            .frame(width: max(geometry.size.width * level, 8))
                    }
                }
            Text(details.joined(separator: " · "))
                .font(Typography.figureCaption)
                .foregroundStyle(Palette.secondaryText)
        }
        .animation(Motion.number, value: level)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Растения

    private var ranked: [Almanac.PlantLine] {
        switch board {
        case .most:
            book.plants.sorted {
                ($0.waterings, $1.name) > ($1.waterings, $0.name)
            }
        case .least:
            book.plants.sorted {
                ($0.waterings, $0.name) < ($1.waterings, $1.name)
            }
        case .driest:
            book.plants.sorted { $0.moisture < $1.moisture }
        }
    }

    private var plantsGroup: some View {
        SproutGroup("Растения") {
            Picker("Растения", selection: $board.animation(Motion.arrange)) {
                ForEach(Board.allCases) { board in
                    Text(board.title).tag(board)
                }
            }
            .pickerStyle(.segmented)
            // По месту, а не по растению: сменили список — строки стоят, а
            // буквы в них перетекают размытием, как проценты на карточке.
            ForEach(Array(ranked.prefix(5).enumerated()),
                    id: \.offset) { item in
                if item.offset > 0 { SproutDivider() }
                NavigationLink(value: StatsRoute.book(item.element.id)) {
                    plant(item.offset + 1, item.element)
                }
                .buttonStyle(.plain)
                .transition(.blurReplace)
            }
            Text("Нажмите на растение — откроется его статистика.")
                .font(Typography.figureCaption)
                .foregroundStyle(Palette.secondaryText)
        }
        .sproutRide()
    }

    private func plant(_ place: Int, _ line: Almanac.PlantLine) -> some View {
        HStack(spacing: 12) {
            Text(place.formatted())
                .font(Typography.detail)
                .foregroundStyle(Palette.secondaryText)
                .monospacedDigit()
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(line.name)
                    .font(Typography.settingRow)
                    .foregroundStyle(Palette.ink)
                    .dataLines()
                    .contentTransition(.numericText())
                Text([line.species, line.room].filter { !$0.isEmpty }
                        .joined(separator: " · "))
                    .font(Typography.figureCaption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
                    .contentTransition(.numericText())
            }
            Spacer(minLength: 8)
            if board == .driest { SourceBadge(estimated: line.estimated) }
            Text(board == .driest
                 ? MoistureStatus.percent(line.moisture,
                                          estimated: line.estimated)
                 : Lang.format("%lld поливов", line.waterings))
                .font(Typography.settingRow)
                .foregroundStyle(board == .driest
                                 ? Palette.level(line.moisture) : Palette.ink)
                .contentTransition(.numericText())
            Image(systemName: "chevron.right")
                .font(Typography.settingNote)
                .foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
