import ImagePlayground
import SwiftUI

/// Экран растения сверху вниз: фото, «Полить сейчас», действия, сведения,
/// заметки и история поливов. Растение берётся из сада по номеру, а не
/// копией: его поливают и правят прямо здесь, а почва подсыхает сама.
struct PlantView: View {
    let plantID: Plant.ID

    @Environment(Garden.self) private var garden
    @Environment(\.dismiss) private var dismiss

    /// Нет Image Playground — нет и «Портрета»: неработающей кнопки не
    /// показываем.
    @Environment(\.supportsImagePlayground) private var playground
    @Environment(\.dynamicTypeSize) private var type
    @State private var narrow = false

    @State private var renaming = false
    @State private var draft = ""

    @State private var moving = false
    @State private var portrayFailed = false
    @State private var roomDraft = ""

    @State private var tuning = false

    @State private var staging = false

    @State private var interval = false

    @State private var diagnosing = false

    @State private var portraying = false

    /// Фото на весь экран, см. `PhotoViewer`.
    @State private var viewing = false
    /// Миниатюра фото растёт в просмотр (`matchedTransitionSource`).
    @Namespace private var photoZoom

    @State private var asking = false

    /// «Спросить о растении» — выбор: по фото («Что с ним?») или вопросом
    /// («Спросить сад» о нём).
    @State private var choosing = false
    /// «Подключить датчик» — лист поиска датчика.
    @State private var linking = false

    /// Открытка для друзей — см. `PosterSheet`.
    @State private var posting = false

    /// Поле заметки — в `PlantJournal`; клавиатуру здесь прячет «Готово».
    @FocusState private var writing: Bool

    /// Отсюда идёт волна полива. Не состоянием — см. `Spot`.
    @State private var spot = Spot()

    @State private var chrome = false

    /// Растёт на каждый полив — кольцо у кнопки, см. `PourRing`.
    @State private var poured = 0

    /// Список записей под графиком — свёрнут: он нужен, чтобы удалить
    /// ошибочную.
    @State private var listing = false
    /// Запись, у которой меняют дату, — лист «Дата полива».
    @State private var retimed = Date()
    @State private var retiming = false
    /// Перерисовка после ответа или отказа: они лежат в настройках телефона.
    @State private var soilTick = 0

    private var plant: Plant? { garden.plant(id: plantID) }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                if let plant {
                    // Без стеклянного контейнера: он склеил бы экран в один слой
                    // и сломал разворачивание карточки.
                    VStack(spacing: Metrics.plantGap) {
                        hero(plant)
                            .hintSpot(.plantPhoto)
                        VStack(spacing: Metrics.actionGap) {
                            pour
                                .hintSpot(.plantPour)
                            tools(plant)
                                .hintSpot(.plantTools)
                        }
                        if let days = Rhythm.suggest(for: plant, log: garden.log) {
                            rhythm(plant, days: days)
                                .transition(.blurReplace)
                        }
                        if let entry = pendingSoil(plant) {
                            soilAsk(entry)
                                .transition(.blurReplace)
                        }
                        if let days = SoilNote.suggest(for: plant, log: garden.log),
                           !adviceHidden(plant) {
                            soilAdvice(plant, days: days)
                                .transition(.blurReplace)
                        }
                        care(plant)
                        if let plan = plant.treatment {
                            TreatmentCard(plant: plant, plan: plan)
                                .transition(.blurReplace)
                        }
                        extras(plant)
                        diary(plant)
                            .hintSpot(.plantDiary)
                        PlantJournal(plant: plant, writing: $writing)
                            .hintSpot(.plantNotes)
                        meta(plant)
                    }
                    .animation(Motion.enter,
                               value: Rhythm.suggest(for: plant, log: garden.log))
                    .onGeometryChange(for: Bool.self) { $0.size.width < 300 }
                        action: { narrow = $0 }
                    .padding(.horizontal, Metrics.contentMargin)
                    .padding(.top, 14)
                    .padding(.bottom, Metrics.barGap)
                    .frame(maxWidth: Metrics.readingWidth)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .background { SproutBackground() }
            .walk(.plant, scroll: reader)
        }
        .navigationTitle(plant?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .sproutSettledEdge()
        // Своя кнопка «назад»: системную не размыть. Жест свайпа от края
        // UIKit с ней выключает — возвращаем его сами.
        .navigationBarBackButtonHidden(true)
        .sproutSwipeBack()
        .toolbar {
            // Без общей подложки панели: она не размывалась — значок
            // проступал, а капсула стояла с первого кадра.
            ToolbarItem(placement: .topBarLeading) { back }
                .sharedBackgroundVisibility(.hidden)
            ToolbarItem(placement: .principal) { title }
            ToolbarItem(placement: .topBarTrailing) { actions }
                .sharedBackgroundVisibility(.hidden)
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Готово", role: .confirm) { writing = false }
            }
        }
        // Панель проступает, отстав от разворачивания карточки. Отставание
        // здесь, а не задержкой анимации — иначе с задержкой шёл бы и уход; и
        // отдельным проходом — смену в проходе появления SwiftUI схлопывает.
        .onAppear {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(Motion.chromeDelay))
                chrome = true
            }
        }
        .alert("Переименовать", isPresented: $renaming) {
            TextField("Кличка", text: $draft)
            Button("Отмена", role: .cancel) {}
            Button("Сохранить") {
                withAnimation(Motion.number) {
                    garden.rename(plantID, to: draft)
                }
            }
        } message: {
            Text("Как теперь зовут растение?")
        }
        .alert("Не вышло", isPresented: $portrayFailed) {
            Button("Понятно", role: .cancel) {}
        } message: {
            Text("Фото не сохранилось. Попробуйте ещё раз.")
        }
        .alert("Новая комната", isPresented: $moving) {
            TextField("Балкон", text: $roomDraft)
            Button("Отмена", role: .cancel) {}
            Button("Переместить") { relocate(to: roomDraft) }
        } message: {
            Text("Растение переедет туда, и комната появится в списке.")
        }
        .sheet(isPresented: $tuning) {
            PlantSettingsView(plantID: plantID).environment(garden)
        }
        .fullScreenCover(isPresented: $viewing) {
            if let plant {
                PhotoViewer(names: gallery(plant))
                    .navigationTransition(.zoom(sourceID: "hero-photo",
                                                in: photoZoom))
            }
        }
        .sheet(isPresented: $posting) {
            PosterSheet(poster: .plant(plantID)).environment(garden)
        }
        .fullScreenCover(isPresented: $staging) {
            PlantAR(plantID: plantID).environment(garden)
        }
        .sheet(isPresented: $interval) {
            IntervalSheet(plantID: plantID).environment(garden)
        }
        .sheet(isPresented: $retiming) {
            RetimeSheet(plantID: plantID, moment: retimed).environment(garden)
        }
        // Один вход на два режима. «Вопросом» есть, пока телефон тянет
        // Apple Intelligence (выключенную лист объяснит); не тянет вовсе —
        // входа нет, кнопка сразу ведёт к «Что с ним?».
        .confirmationDialog("Спросить о растении", isPresented: $choosing,
                            titleVisibility: .visible) {
            Button("По фото") { diagnosing = true }
            Button("Вопросом") { asking = true }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Разбирается на телефоне, ничего не отправляется.")
        }
        .sheet(isPresented: $diagnosing) {
            DiagnosisSheet(plantID: plantID).environment(garden)
        }
        .sheet(isPresented: $asking) {
            AskView(focus: plantID).environment(garden)
        }
        .sheet(isPresented: $linking) {
            SensorPicker(plantID: plantID).environment(garden)
        }
        // Стиль выбирают в самом листе; готовый портрет встаёт обложкой.
        .imagePlaygroundSheet(isPresented: $portraying, concepts: concepts,
                              sourceImage: likeness) { file in
            portray(file)
        }
        // Растение удалили — экран закрывается сам; вернуть можно с плашки
        // внизу.
        .onChange(of: plant == nil) { _, gone in
            if gone { close() }
        }
    }

    private var back: some View {
        Button { close() } label: {
            Image(systemName: "chevron.backward").cornerGlyph()
        }
        .cornerButton()
        .accessibilityLabel("Назад")
        .modifier(Chrome(shown: chrome))
        .sproutRide()
    }

    /// Свой заголовок: системный появляется разом, его не размыть.
    private var title: some View {
        Text(plant?.name ?? "")
            .font(Typography.navTitle)
            .foregroundStyle(Palette.ink)
            .lineLimit(1)
            .contentTransition(.numericText())
            .modifier(Chrome(shown: chrome))
            .sproutRide()
    }

    /// `.button` заставляет меню принять стиль кнопки. Полива здесь нет — он
    /// большой кнопкой под фото.
    private var actions: some View {
        Menu {
            Button {
                draft = plant?.name ?? ""
                renaming = true
            } label: {
                Label("Переименовать", systemImage: "pencil")
            }
            Button { tuning = true } label: {
                Label("Настройки", systemImage: "slider.horizontal.3")
            }
            if playground {
                Button { portraying = true } label: {
                    Label(portrayed ? "Новый портрет" : "Портрет",
                          systemImage: "apple.image.playground")
                }
                if portrayed {
                    Button(action: unportray) {
                        Label("Вернуть фото", systemImage: "photo")
                    }
                }
            }
            // Без Apple Intelligence вовсе спрашивать некого — остаётся
            // разбор по фото.
            if Muse.offered {
                Button { choosing = true } label: {
                    Label("Спросить о растении",
                          systemImage: "bubble.left.and.text.bubble.right")
                }
            } else {
                Button { diagnosing = true } label: {
                    Label("Что с ним?", systemImage: "stethoscope")
                }
            }
            // Черенок — кодом в переписку: друг посадит его со всем уходом.
            if let plant {
                ShareLink(item: Cutting(plant: plant, from: garden.signed).card) {
                    Label("Поделиться", systemImage: "square.and.arrow.up")
                }
            }
            // А это — картинкой, просто показать.
            Button { posting = true } label: {
                Label("Поделиться карточкой", systemImage: "photo.on.rectangle")
            }
            if Tags.ready {
                Button { Tags.shared.write(plantID) } label: {
                    Label("Привязать метку",
                          systemImage: "sensor.tag.radiowaves.forward")
                }
            }
            if Settings.shared.hints {
                Button { Coach.shared.start(.plant) } label: {
                    Label("Подсказки", systemImage: "questionmark.circle")
                }
            }
            MoveMenu(current: garden.roomName(of: plantID),
                     rooms: garden.rooms.map(\.name),
                     move: relocate,
                     ask: {
                         roomDraft = ""
                         moving = true
                     })
            Divider()
            Button { Bin.shared.askRetire(plantID, in: garden) } label: {
                Label("Растение погибло — в архив", systemImage: "archivebox")
            }
            Button(role: .destructive) { toss() } label: {
                Label("Удалить", systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis").cornerGlyph()
        }
        .menuStyle(.button)
        .cornerButton()
        .accessibilityLabel("Ещё")
        .modifier(Chrome(shown: chrome))
        .sproutRide()
    }

    /// Закрытие ждёт, пока панель растворится: на складывание UIKit снимает с
    /// неё кадр, и иначе в нём была бы резкая панель. Потянули экран вниз —
    /// закрывает само разворачивание, мимо этого.
    private func close() {
        writing = false
        chrome = false
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(Motion.chromeLead))
            dismiss()
        }
    }

    /// Полив с анимацией, иначе тревожная тень гасла бы щелчком. Влажную
    /// землю — сперва вопрос, см. `Overflow`.
    private func water() {
        Overflow.shared.water(plantID, in: garden, source: .plant) { [self] in
            poured += 1
            Cheer.shared.now(from: spot.rect)
            Feel.water()
        }
    }

    /// Сперва вопрос; красное идёт от плашки с фото.
    private func toss() {
        Bin.shared.ask(plantID, from: spot.rect, in: garden)
    }

    private func relocate(to room: String) {
        withAnimation(Motion.number) { garden.relocate(plantID, to: room) }
    }

    private var portrayed: Bool { plant?.portrait != nil }

    /// Понятие для листа — вид растения, см. `Portrait`.
    private var concepts: [ImagePlaygroundConcept] {
        guard let plant else { return [] }
        return Portrait.concepts(for: plant)
            .map { ImagePlaygroundConcept.text($0) }
    }

    /// Затравка портрета — своё фото, а нет его — рисунок вида. Прежний
    /// портрет затравкой не берём: новый рисуется с натуры.
    private var likeness: Image? {
        guard let plant else { return nil }
        if let shot = plant.shot, let image = Snapshot.image(shot) {
            return Image(uiImage: image)
        }
        return Image(plant.photo)
    }

    private func portray(_ file: URL) {
        // Портрет не записался — прежняя обложка остаётся, хозяин узнаёт.
        guard let name = Snapshot.keep(contentsOf: file) else {
            portrayFailed = true
            return
        }
        withAnimation(Motion.appear) { garden.portray(plantID, file: name) }
        Feel.done()
    }

    /// «Вернуть фото»: портрет уходит, обложкой снова снимок.
    private func unportray() {
        withAnimation(Motion.appear) { garden.unportray(plantID) }
        Feel.toss()
    }

    private func forget(_ moment: Date) {
        withAnimation(Motion.appear) {
            garden.forget(Watering(plant: plantID, when: moment))
        }
        Feel.toss()
    }

    /// «Полил вчера»: запись на вчера в то же время суток; раньше полудня
    /// сейчас — на двенадцать часов вчера.
    /// Запись отменяется «Вернуть» в плашке, как обычный полив (`Bin.past`).
    private func waterYesterday() {
        let calendar = Calendar.current
        let now = Date()
        let hour = calendar.component(.hour, from: now) < 12 ? 12 : nil
        var moment = calendar.date(byAdding: .day, value: -1, to: now) ?? now
        if let hour {
            moment = calendar.date(bySettingHour: hour, minute: 0, second: 0,
                                   of: moment) ?? moment
        }
        Bin.shared.past(plantID, at: moment, in: garden)
        Feel.toss()
    }

    /// Снимки для просмотра: портрет и своё фото, у которых есть файл.
    /// Нет ни того ни другого (рисунок вида) — просмотра нет.
    private func gallery(_ plant: Plant) -> [String] {
        var names: [String] = []
        for name in [plant.portrait, plant.shot] {
            if let name, !names.contains(name), Snapshot.image(name) != nil {
                names.append(name)
            }
        }
        return names
    }

    /// Ширина берётся у самой колонки: она меняется и без смены класса
    /// размера окна. AnyLayout сохраняет источник перехода к снимку.
    private func hero(_ plant: Plant) -> some View {
        let photoLayout = narrow || type >= .xxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
        let readingLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 10))
        let canView = Snapshot.cover(plant) != nil
        return photoLayout {
            PlantPhoto(plant: plant, radius: 18)
                .frame(width: Metrics.heroPhoto, height: Metrics.heroPhoto)
                .matchedTransitionSource(id: "hero-photo", in: photoZoom)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) }
                    action: { spot.rect = $0 }
                .contentShape(.rect)
                .onTapGesture { if canView { viewing = true } }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(plant.name)
                .accessibilityAddTraits(canView ? .isButton : [])
                .accessibilityHint(canView ? "Открыть фото" : "")
                .accessibilityHidden(!canView)
            VStack(alignment: .leading, spacing: 8) {
                readingLayout {
                    MoistureRing(moisture: plant.moisture, status: plant.status,
                                 label: plant.moistureLabel,
                                 spoken: plant.moistureSpoken)
                    VStack(alignment: .leading, spacing: 4) {
                        StatusLabel(status: plant.status)
                            .font(Typography.detail)
                            .foregroundStyle(Palette.ink)
                            .animation(Motion.number, value: plant.status)
                        SourceBadge(estimated: plant.estimated)
                        Text(SoilNote.reason(for: plant, log: garden.log))
                            .font(Typography.settingNote)
                            .foregroundStyle(Palette.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Text(garden.wateringLabel(plant))
                    .font(Typography.settingNote)
                    .foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.numericText())
                intervalChip(plant)
                toxicity(plant)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .sproutPlate(in: plate)
        .modifier(PlantGlow(plant: plant, shape: plate))
        .animation(Motion.number, value: plant.moisture)
        // Отсюда волна трогается — эта плашка подпрыгивает первой.
        .sproutRide()
    }

    /// «Раз в 9 дней ›» — срок полива; нажатие открывает лист со степпером.
    private func intervalChip(_ plant: Plant) -> some View {
        Button { interval = true } label: {
            HStack(spacing: 4) {
                Text(Species.periodLabel(plant.dryingDays))
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.bold))
            }
            .font(Typography.settingNote.weight(.medium))
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 10)
            .frame(minHeight: 44)
            .contentShape(.capsule)
        }
        .buttonStyle(.glass)
        .accessibilityHint("Меняет срок полива")
    }

    /// Токсичность — чипом со значком; цвет из токенов, как у тревоги:
    /// смертельное красным, ядовитое оранжевым, безопасное обычным.
    @ViewBuilder
    private func toxicity(_ plant: Plant) -> some View {
        if let danger = Toxicity.of(plant.species) {
            let color = tone(of: danger)
            HStack(spacing: 6) {
                Label(danger.line, systemImage: symbol(of: danger))
                    .font(Typography.settingNote.weight(.medium))
                    .foregroundStyle(color)
                    .fixedSize(horizontal: false, vertical: true)
                TermHint(.pets)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(color.opacity(0.12)))
        }
    }

    private func symbol(of danger: Toxicity) -> String {
        switch danger {
        case .safe: "checkmark.shield"
        case .toxic: "exclamationmark.triangle.fill"
        case .lily, .deadly: "exclamationmark.octagon.fill"
        }
    }

    /// Главное действие экрана — широкой синей кнопкой, как в системных
    /// приложениях iOS 26. Земля ещё влажная — кнопка вторичная, под ней
    /// почему: лишний полив вреден, нажатие переспросит.
    @ViewBuilder
    private var pour: some View {
        if let wet = garden.wetCheck(plantID) {
            VStack(spacing: 6) {
                Button(action: water) { pourLabel }
                    .buttonStyle(.glass)
                    .controlSize(.extraLarge)
                    .pourRing(Capsule(), trigger: poured)
                Text(Lang.format("Земля ещё влажная (%@)", MoistureStatus.percent(
                    wet, estimated: plant?.estimated ?? true)))
                    .font(Typography.settingNote)
                    .foregroundStyle(Palette.secondaryText)
            }
            .sproutRide()
        } else {
            Button(action: water) { pourLabel }
                .buttonStyle(.glassProminent)
                .tint(Palette.accentFill)
                .controlSize(.extraLarge)
                .pourRing(Capsule(), trigger: poured)
                .sproutRide()
        }
    }

    private var pourLabel: some View {
        Label("Полить сейчас", systemImage: "drop.fill")
            .font(Typography.detail)
            .frame(maxWidth: .infinity)
    }

    private enum Tile { case ar, ask, share, settings }

    /// Плитки по доступному: без AR и без разбора вопросом остальные
    /// занимают весь ряд.
    private var tiles: [Tile] {
        (PlantAR.available ? [.ar] : []) + [.ask, .share, .settings]
    }

    /// Сначала сохраняем место под подписи, затем сокращаем число колонок.
    private func tools(_ plant: Plant) -> some View {
        let all = tiles
        let columns = type.isAccessibilitySize ? 1 : (narrow || type >= .xxLarge ? 2 : all.count)
        return VStack(spacing: Metrics.actionGap) {
            ForEach(Array(stride(from: 0, to: all.count, by: columns)),
                    id: \.self) { start in
                HStack(spacing: Metrics.actionGap) {
                    ForEach(all[start..<min(start + columns, all.count)],
                            id: \.self) { tile($0, plant) }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .sproutRide()
    }

    @ViewBuilder
    private func tile(_ tile: Tile, _ plant: Plant) -> some View {
        switch tile {
        case .ar:
            tool("В AR", action: { staging = true }) {
                ModelMark(plant: plant)
            }
        case .ask:
            if Muse.offered {
                tool("Спросить", icon: "bubble.left.and.text.bubble.right") {
                    choosing = true
                }
            } else {
                tool("Что с ним?", icon: "stethoscope") { diagnosing = true }
            }
        case .share:
            tool("Поделиться", icon: "square.and.arrow.up") { posting = true }
        case .settings:
            tool("Настройки", icon: "slider.horizontal.3") { tuning = true }
        }
    }

    private func tool(_ title: LocalizedStringKey, icon: String,
                      action: @escaping () -> Void) -> some View {
        tool(title, action: action) { Image(systemName: icon) }
    }

    /// Знак над подписью — в строку высотой с текст: значок, проценты и
    /// крутилка сменяют друг друга, не толкая кнопку.
    private func tool(_ title: LocalizedStringKey, action: @escaping () -> Void,
                      @ViewBuilder mark: () -> some View) -> some View {
        // Стекло — своё, а не стилем кнопки: у стиля поля шире, и подписи
        // в квадрате не хватало места.
        Button(action: action) {
            VStack(spacing: 6) {
                Text(Bench.percent(1))
                    .hidden()
                    .overlay { mark() }
                    .font(Typography.navTitle)
                Text(title)
                    .font(Typography.settingNote.weight(.medium))
                    .multilineTextAlignment(.center)
                    .lineLimit(type.isAccessibilitySize ? nil : 3)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Palette.ink)
            .padding(6)
            .frame(maxWidth: .infinity, minHeight: Metrics.toolTile)
            .modifier(ToolGlass())
            .contentShape(.rect(cornerRadius: Metrics.toolRadius))
        }
        .buttonStyle(SproutPress())
    }

    private var answerLayout: AnyLayout {
        if narrow || type >= .xLarge {
            return AnyLayout(VStackLayout(spacing: Metrics.actionGap))
        }
        return AnyLayout(HStackLayout(spacing: Metrics.actionGap))
    }

    /// Поливают раньше срока — предложение сократить его. Отказ запоминается:
    /// то же предложение больше не всплывёт.
    private func rhythm(_ plant: Plant, days: Double) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Label("Поливаете раньше срока",
                      systemImage: "calendar.badge.clock")
                    .font(Typography.detail)
                    .foregroundStyle(Palette.ink)
                TermHint(.rhythm)
            }
            Text(Lang.format("Похоже, земля сохнет быстрее: %1$@ вместо %2$@.",
                             Species.periodPhrase(days),
                             Species.periodPhrase(plant.dryingDays)))
                .font(Typography.settingNote)
                .foregroundStyle(Palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            answerLayout {
                Button { adopt(days) } label: {
                    Text("Поменять срок")
                        .fixedSize(horizontal: false, vertical: true)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .tint(Palette.accentFill)
                Button {
                    withAnimation(Motion.enter) { garden.quiet(plantID, days) }
                } label: {
                    Text("Оставить")
                        .fixedSize(horizontal: false, vertical: true)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
            }
            .font(Typography.settingRow)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 25)
        .padding(.vertical, 22)
        .sproutPlate(in: plate)
        .sproutRide()
    }

    /// Последний полив рукой, на который ещё не ответили «Как земля была?»:
    /// не старше суток, у растения без датчика, и не пропущенный.
    private func pendingSoil(_ plant: Plant) -> Watering? {
        guard plant.sensor == nil,
              let last = garden.log.filter({ $0.plant == plant.id })
                  .max(by: { $0.when < $1.when }),
              last.soil == nil,
              Date().timeIntervalSince(last.when) < 86_400,
              !soilSkips.contains(skipKey(last))
        else { return nil }
        return last
    }

    private var soilSkips: Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: "soil.skipped") ?? [])
    }

    private func skipKey(_ entry: Watering) -> String {
        "\(entry.plant)|\(entry.when.timeIntervalSince1970)"
    }

    /// Предложение срока отклонили до нового ответа: помним ответ, на
    /// котором отказались.
    private func adviceHidden(_ plant: Plant) -> Bool {
        guard let latest = SoilNote.answered(for: plant, log: garden.log).last
        else { return false }
        return UserDefaults.standard.double(forKey: "soil.advice.\(plant.id)")
            == latest.when.timeIntervalSince1970
    }

    /// Вопрос о земле после полива рукой: заголовок и три ответа, «×» —
    /// пропустить (стандартная круглая кнопка).
    private func soilAsk(_ entry: Watering) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Как земля была?")
                    .font(Typography.detail)
                    .foregroundStyle(Palette.ink)
                soilChoices(entry)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { soilAskDismiss(entry) } label: {
                Image(systemName: "xmark").cornerGlyph()
            }
            .cornerButton()
            .accessibilityLabel("Пропустить")
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sproutPlate(in: plate)
        .sproutRide()
    }

    private func soilAskDismiss(_ entry: Watering) {
        var skips = Array(soilSkips)
        skips.append(skipKey(entry))
        UserDefaults.standard.set(skips, forKey: "soil.skipped")
        soilTick += 1
    }

    /// Ответы в ряд; если на ширине не помещаются — столбиком.
    @ViewBuilder
    private func soilChoices(_ entry: Watering) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { soilChoiceButtons(entry) }
            VStack(alignment: .leading, spacing: 8) { soilChoiceButtons(entry) }
        }
    }

    @ViewBuilder
    private func soilChoiceButtons(_ entry: Watering) -> some View {
        soilChoice(Lang.key("Сухая"), .dry, entry)
        soilChoice(Lang.key("В самый раз"), .fine, entry)
        soilChoice(Lang.key("Ещё влажная"), .wet, entry)
    }

    private func soilChoice(_ title: String, _ soil: Soil,
                            _ entry: Watering) -> some View {
        Button {
            withAnimation(Motion.enter) { garden.note(soil: soil, for: entry) }
            Feel.toss()
        } label: {
            Text(Lang.text(title))
                .font(Typography.settingNote.weight(.medium))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
    }

    /// Два ответа подряд — предложение срока. Меняет срок только кнопка
    /// «Изменить» (тот же `adopt`, что у ритма); «Не сейчас» прячет до
    /// нового ответа.
    private func soilAdvice(_ plant: Plant, days: Double) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Земля говорит", systemImage: "drop.halffull")
                .font(Typography.detail)
                .foregroundStyle(Palette.ink)
            Text(days > plant.dryingDays
                 ? Lang.format("Увеличить интервал до %lld дн?", Int(days))
                 : Lang.format("Сократить до %lld дн?", Int(days)))
                .font(Typography.settingNote)
                .foregroundStyle(Palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            answerLayout {
                Button { adopt(days) } label: {
                    Text("Изменить")
                        .fixedSize(horizontal: false, vertical: true)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .tint(Palette.accentFill)
                Button {
                    if let latest = SoilNote.answered(for: plant, log: garden.log).last {
                        UserDefaults.standard.set(latest.when.timeIntervalSince1970,
                                                  forKey: "soil.advice.\(plant.id)")
                    }
                    soilTick += 1
                } label: {
                    Text("Не сейчас")
                        .fixedSize(horizontal: false, vertical: true)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
            }
            .font(Typography.settingRow)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 25)
        .padding(.vertical, 22)
        .sproutPlate(in: plate)
        .sproutRide()
    }

    private func adopt(_ days: Double) {
        guard let plant else { return }
        withAnimation(Motion.number) {
            garden.tune(plantID, name: plant.name, species: plant.species,
                        dryingDays: days)
        }
        Feel.done()
    }

    /// Подкормка, пересадка и мелкий уход: сколько осталось и кнопка
    /// «сделал». Всё выключено в настройках растения — плашки нет.
    @ViewBuilder
    private func care(_ plant: Plant) -> some View {
        let tending = plant.tending
        let errands = tending.errands
        if tending.feedEvery != nil || tending.repotEvery != nil
            || !errands.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                Text("Уход")
                    .font(Typography.groupTitle)
                    .foregroundStyle(Palette.secondaryText)
                if let line = tending.feedLabel {
                    chore(line, due: tending.feedDue, done: "Подкормил",
                          icon: "sparkles", term: .feeding) {
                        garden.feed(plantID)
                        Cabinet.shared.deed(.feeder)
                    }
                }
                if let line = tending.repotLabel {
                    chore(line, due: tending.repotDue, done: "Пересадил",
                          icon: "arrow.up.bin", term: .repotting) {
                        garden.repot(plantID)
                    }
                }
                ForEach(errands) { duty in
                    if let line = tending.label(duty) {
                        chore(line, due: tending.due(duty),
                              done: LocalizedStringKey(duty.done),
                              icon: duty.icon) {
                            garden.did(duty, on: plantID)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 25)
            .padding(.vertical, 22)
            .sproutPlate(in: plate)
            .sproutRide()
        }
    }

    /// Срок — переходом цифр; пора — синим, как всё, что ждёт действия.
    private func chore(_ line: String, due: Bool, done: LocalizedStringKey,
                       icon: String, term: Term? = nil,
                       action: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                Text(line)
                    .font(Typography.detail)
                    .foregroundStyle(due ? Palette.accent : Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.numericText())
                if let term { TermHint(term) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                withAnimation(Motion.number) { action() }
                Feel.done()
            } label: {
                Label(done, systemImage: icon)
                    .font(Typography.settingNote)
                    .lineLimit(1)
                    .fixedSize()
            }
            .buttonStyle(.glass)
        }
    }

    /// Редкое под уходом: датчик, чужой полив, сезон и погода. Нечего
    /// сказать — плашки нет.
    @ViewBuilder
    private func extras(_ plant: Plant) -> some View {
        let paid = credit(plant)
        let season = Season.line(stretch: Season.stretch)
        let weather = weatherLine(plant)
        if plant.sensor == nil || paid != nil || season != nil
            || weather != nil {
            VStack(alignment: .leading, spacing: 14) {
                if plant.sensor == nil {
                    Button { linking = true } label: {
                        Label("Подключить датчик — точная влажность",
                              systemImage: "sensor.fill")
                            .font(Typography.settingNote)
                    }
                    .buttonStyle(.glass)
                }
                if let paid {
                    fact(paid)
                        .transition(.blurReplace)
                }
                if let season { fact(season) }
                if let weather { fact(weather, term: .weather) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 25)
            .padding(.vertical, 22)
            .sproutPlate(in: plate)
            .sproutRide()
        }
    }

    private func weatherLine(_ plant: Plant) -> String? {
        guard Settings.shared.weather, let climate = Settings.shared.climate,
              climate.fresh()
        else { return nil }
        return climate.line(outdoor: Climate.outdoor(
            garden.roomName(of: plant.id) ?? ""))
    }

    /// «вид · комната · добавлен» одной строкой в самом низу.
    private func meta(_ plant: Plant) -> some View {
        let parts = [plant.species, garden.roomName(of: plant.id),
                     plant.addedLabel]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
        return Text(parts.joined(separator: " · "))
            .font(Typography.settingNote)
            .foregroundStyle(Palette.secondaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .sproutRide()
    }

    /// История поливов: сколько и как часто, график высыхания и, под
    /// раскрывашкой, сами записи. Новое приходит `blurReplace`, числа —
    /// переходом цифр.
    private func diary(_ plant: Plant) -> some View {
        let diary = Diary.of(garden.log, plant: plant.id)
        return VStack(alignment: .leading, spacing: Metrics.diaryGap) {
            Text("Поливы")
                .font(Typography.groupTitle)
                .foregroundStyle(Palette.secondaryText)
            Button { waterYesterday() } label: {
                Label("Полил вчера", systemImage: "drop.fill")
                    .font(Typography.settingRow)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            Text("Забыли отметить вчерашний полив — запишем его на вчера.")
                .font(Typography.settingNote)
                .foregroundStyle(Palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            if diary.entries.isEmpty {
                Text("Поливов ещё не было.")
                    .font(Typography.settingNote)
                    .foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.blurReplace)
            } else {
                tally(diary)
                    .transition(.blurReplace)
                DryingChart(points: Diary.curve(garden.log, plant: plant))
                    .transition(.blurReplace)
                DisclosureGroup(isExpanded: $listing.animation(Motion.pill)) {
                    VStack(alignment: .leading, spacing: Metrics.diaryGap) {
                        ForEach(Array(diary.entries.prefix(Diary.shown)),
                                id: \.self) { moment in
                            entry(moment)
                                .transition(.blurReplace)
                        }
                        ForEach(Array(garden.skips.filter { $0.plant == plant.id }
                            .suffix(5).enumerated()), id: \.offset) { _, skip in
                            skipLine(skip)
                        }
                        Text("Ошибочную запись удалит долгое нажатие.")
                            .font(Typography.settingNote)
                            .foregroundStyle(Palette.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 4)
                    }
                    .padding(.top, 8)
                } label: {
                    Text("Записи")
                        .font(Typography.settingRow)
                        .foregroundStyle(Palette.ink)
                }
                .tint(Palette.accent)
                .transition(.blurReplace)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 25)
        .padding(.vertical, 22)
        .sproutPlate(in: plate)
        .sproutRide()
    }

    /// Пропущенный полив — строкой в «Записях», см. `Outdoor`.
    private func skipLine(_ skip: Outdoor.Skip) -> some View {
        Text(Self.skipText(skip))
            .font(Typography.settingNote)
            .foregroundStyle(Palette.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }

    static func skipText(_ skip: Outdoor.Skip) -> String {
        switch skip.reason {
        case .frost:
            return Lang.text("Заморозок — полив пропущен")
        case .winter:
            return Lang.text("Зима — уличные растения отдыхают")
        case .rain:
            let calendar = Calendar.current
            let when = calendar.isDateInToday(skip.day) ? Lang.text("сегодня")
                : calendar.isDateInYesterday(skip.day) ? Lang.text("вчера")
                : skip.day.formatted(.dateTime.day().month(.wide)
                    .locale(Lang.locale))
            let mm = Lang.format("%@ мм", String(Int((skip.millimeters ?? 0).rounded())))
            return Lang.format("Дождь %@, %@ — полив пропущен", when, mm)
        }
    }

    private func tally(_ diary: Diary) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 28) {
            figure(diary.total.formatted(), caption: "Всего")
            if let average = diary.average {
                figure(Diary.rhythm(average), caption: "В среднем")
                    .transition(.blurReplace)
            }
        }
        .padding(.bottom, 4)
    }

    private func figure(_ value: String,
                        caption: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(Typography.detail)
                .foregroundStyle(Palette.ink)
                .contentTransition(.numericText())
            Text(caption)
                .font(Typography.figureCaption)
                .foregroundStyle(Palette.secondaryText)
        }
    }

    /// Удалить — долгим нажатием: запись маленькая, смахивание по ней
    /// спорило бы с прокруткой. В общем саду под чужим поливом — кто полил.
    private func entry(_ moment: Date) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "drop.fill")
                .font(Typography.settingNote)
                .foregroundStyle(Palette.water)
            VStack(alignment: .leading, spacing: 2) {
                Text(Diary.label(moment))
                    .font(Typography.settingRow)
                    .foregroundStyle(Palette.ink)
                if let who = signature(of: moment) {
                    Text(who)
                        .font(Typography.settingNote)
                        .foregroundStyle(Palette.secondaryText)
                }
                if waiting(moment) {
                    PendingBadge()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.contextMenuPreview,
                      RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contextMenu {
            Button {
                retimed = moment
                retiming = true
            } label: {
                Label("Изменить дату…", systemImage: "calendar")
            }
            Button(role: .destructive) { forget(moment) } label: {
                Label("Удалить запись", systemImage: "trash")
            }
        }
    }

    private var plate: RoundedRectangle {
        RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
    }

    /// Последний полив — чужой: «Полила Маша, 9:55». Свой не подписываем.
    private func credit(_ plant: Plant) -> String? {
        guard Kinship.enabled,
              let last = garden.log.last(where: { $0.plant == plant.id })
        else { return nil }
        return Kinship.shared.credit(last)
    }

    /// Полив общего сада, ещё не ушедший в iCloud.
    private func waiting(_ moment: Date) -> Bool {
        guard Kinship.enabled,
              let entry = garden.log.last(where: {
                  $0.plant == plantID && $0.when == moment
              })
        else { return false }
        return Kinship.shared.waiting(entry)
    }

    /// Кто полил в этот миг, если не хозяин телефона: «Полила Маша».
    private func signature(of moment: Date) -> String? {
        guard Kinship.enabled,
              let entry = garden.log.last(where: {
                  $0.plant == plantID && $0.when == moment
              })
        else { return nil }
        return Kinship.shared.signature(entry)
    }

    private func fact(_ text: String, term: Term? = nil,
                      tone: Color = Palette.ink) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("•")
            Text(text)
            if let term { TermHint(term) }
        }
        .font(Typography.detail)
        .foregroundStyle(tone)
    }

    /// Смертельное — красным, ядовитое — оранжевым, как тень тревоги;
    /// безопасное — обычным цветом: хорошая новость не кричит.
    private func tone(of danger: Toxicity) -> Color {
        switch danger {
        case .safe: Palette.ink
        case .toxic: Palette.warn
        case .lily, .deadly: Palette.alarm
        }
    }
}

/// Проступание из размытия, как верх экрана альбома в Музыке. Анимация
/// объявлена у самой вью: содержимое панели живёт в UIKit, и `withAnimation`
/// снаружи до него не доходит.
private struct Chrome: ViewModifier {
    let shown: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .blur(radius: shown || reduceMotion ? 0 : Metrics.chromeBlur)
            .opacity(shown ? 1 : 0)
            .animation(shown ? Motion.chrome : Motion.chromeOut, value: shown)
    }
}

/// Знак на кнопке AR: значок, а пока собирается своя модель по снимку —
/// её проценты. AR открывается и тогда: до конца сборки в нём модель вида.
/// Своим вью: доли меняются на каждый процент, и перерисовываться с ними
/// должен знак, а не весь экран.
private struct ModelMark: View {
    let plant: Plant

    var body: some View {
        let share = Bench.shared.share(plant)
        Group {
            if let share, share < 1 {
                Text(Bench.percent(share))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            } else {
                Image(systemName: "arkit")
            }
        }
        .animation(Motion.number, value: share)
    }
}

/// Кольцо влажности: дуга цвета статуса и процент в середине.
private struct MoistureRing: View {
    let moisture: Double
    let status: MoistureStatus
    let label: String
    /// Фраза для VoiceOver: процент, откуда он и срок.
    let spoken: String

    var body: some View {
        ZStack {
            Circle()
                .stroke(Palette.ink.opacity(0.08), lineWidth: 5)
            Circle()
                .trim(from: 0, to: min(max(moisture, 0), 1))
                .stroke(StatusStyle.color(status.tone),
                        style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(label)
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 7)
        }
        .frame(width: Metrics.heroRing, height: Metrics.heroRing)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
}

/// Стекло плитки-инструмента, которое откликается на нажатие (`interactive`):
/// системное стекло подсвечивается и пружинит под пальцем. При «Понижении
/// прозрачности» — непрозрачная карточка, как у `sproutGlass`.
private struct ToolGlass: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var solid

    @ViewBuilder
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.toolRadius,
                                     style: .continuous)
        if solid {
            content.background(Palette.card, in: shape)
        } else {
            content.glassEffect(.regular.interactive(), in: shape)
        }
    }
}
