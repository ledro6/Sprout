import SwiftUI

/// Настройки растения: кличка, вид, комната и срок полива. Правки копятся в
/// черновике и ложатся в сад по «Готово», отмена ничего не трогает. Пока в
/// листе есть правки, смахнуть его нельзя: они пропали бы молча.
struct PlantSettingsView: View {
    let plantID: Plant.ID

    @Environment(Garden.self) private var garden
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var species = ""
    @State private var room = ""
    @State private var period: Double = 7
    @State private var reminderDraft: Bool?

    /// Подкормка: напоминать ли и раз в сколько дней; пересадка — в месяцах,
    /// пусто — не напоминать.
    @State private var feeds = true
    @State private var feedEvery: Double = 21
    @State private var repotMonths: Int?

    /// Мелкий уход: раз в сколько дней; ноль — не напоминать.
    @State private var duties: [Duty: Int] = [:]

    @State private var naming = false
    @State private var newRoom = ""
    /// Имя датчика в поле «Назвать».
    @State private var sensorName = ""

    @State private var linking = false

    @FocusState private var typing: Bool

    private var plant: Plant? { garden.plant(id: plantID) }

    var body: some View {
        NavigationStack {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: Metrics.groupGap) {
                        about
                            .hintSpot(.tuningAbout)
                        habits
                            .hintSpot(.tuningHabits)
                        tending
                            .hintSpot(.tuningTending)
                        errands
                        sensor
                    }
                    .padding(.horizontal, Metrics.contentMargin)
                    .padding(.top, 4)
                    .padding(.bottom, 40)
                    .frame(maxWidth: Metrics.readingWidth)
                }
                .scrollDismissesKeyboard(.interactively)
                .background { SproutBackground() }
                .walk(.tuning, scroll: reader)
            }
            .navigationTitle("Настройки растения")
            .navigationBarTitleDisplayMode(.inline)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .sproutSettledEdge()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Отмена", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово", role: .confirm) { save() }
                        .disabled(!valid)
                }
            }
        }
        .interactiveDismissDisabled(changed)
        .onAppear(perform: load)
        .onChange(of: plant == nil) { _, gone in
            if gone { dismiss() }
        }
        .sheet(isPresented: $linking) {
            SensorPicker(plantID: plantID).environment(garden)
        }
        .alert("Новая комната", isPresented: $naming) {
            TextField("Балкон", text: $newRoom)
            Button("Отмена", role: .cancel) {}
            Button("Выбрать") {
                let trimmed = newRoom
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { room = trimmed }
            }
        } message: {
            Text("Комната появится, когда вы нажмёте «Готово».")
        }
    }

    // MARK: - Растение

    private var about: some View {
        SproutGroup("Растение") {
            SproutBlock("Кличка") {
                TextField("Баксик", text: $name)
                    .textFieldStyle(.plain)
                    .font(Typography.settingRow)
                    .focused($typing)
                    .submitLabel(.done)
            }

            SproutDivider()

            SproutBlock("Вид") {
                TextField("Монстера", text: $species)
                    .textFieldStyle(.plain)
                    .font(Typography.settingRow)
                    .focused($typing)
                    .submitLabel(.done)
                PetNote(species: species)
            }
        }
    }

    // MARK: - Уход

    private var habits: some View {
        SproutGroup("Уход") {
            SproutBlock("Комната") {
                Menu {
                    Picker("Комната", selection: $room) {
                        ForEach(rooms, id: \.self) { Text($0).tag($0) }
                    }
                    Divider()
                    Button("Новая комната…") {
                        newRoom = ""
                        naming = true
                    }
                } label: {
                    field(room)
                }
            }

            SproutDivider()

            SproutBlock("Полив", term: .period) {
                PeriodStepper(days: $period)

                Text(forecast)
                    .font(Typography.settingNote)
                    .foregroundStyle(Palette.secondaryText)
                    .contentTransition(.numericText())

                if let usual = suggestion {
                    Button {
                        withAnimation(Motion.number) { period = usual }
                        Feel.pick()
                    } label: {
                        Label(usualLine(usual), systemImage: "sparkles")
                            .font(Typography.settingNote)
                    }
                    .buttonStyle(.glass)
                    .transition(.blurReplace)
                }
            }
            .animation(Motion.number, value: period)
            .animation(Motion.enter, value: suggestion)

            SproutDivider()

            Toggle("Напоминать о поливе", isOn: Binding(
                get: { reminderDraft ?? (plant?.hushed != true) },
                set: { reminderDraft = $0 }
            ))
            .font(Typography.settingRow)
            .foregroundStyle(Palette.ink)
        }
    }

    // MARK: - Подкормка и пересадка

    private var tending: some View {
        SproutGroup("Подкормка и пересадка") {
            HStack(spacing: 12) {
                Text("Напоминать о подкормке")
                    .font(Typography.settingRow)
                    .foregroundStyle(Palette.ink)
                TermHint(.feeding)
                Spacer(minLength: 0)
                Toggle("Напоминать о подкормке", isOn: $feeds.animation(Motion.enter))
                    .labelsHidden()
            }
            if feeds {
                PeriodStepper(days: $feedEvery)
                    .transition(.blurReplace)
            }

            SproutDivider()

            SproutBlock("Пересадка", term: .repotting) {
                Menu {
                    Picker("Пересадка", selection: $repotMonths) {
                        Text("Не напоминать").tag(Int?.none)
                        ForEach(Care.repotMonths, id: \.self) { months in
                            Text(Lang.format("Раз в %lld месяцев", months))
                                .tag(Int?.some(months))
                        }
                    }
                } label: {
                    field(repotMonths.map { Lang.format("Раз в %lld месяцев", $0) }
                          ?? Lang.text("Не напоминать"))
                }
            }
        }
    }

    // MARK: - Датчик

    /// Новое имя датчика; пустое не сохраняем — останется прежнее.
    private func renameSensor() {
        let name = sensorName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var sensor = plant?.sensor, !name.isEmpty, name != sensor.name
        else { return }
        sensor.name = name
        garden.link(plantID, sensor: sensor)
    }

    /// Датчик влажности: привязан — чей, что показывает и метки шкалы;
    /// нет — привязать. Действия ложатся в сад сразу, мимо «Готово»: это
    /// не черновик, а устройство.
    private var sensor: some View {
        SproutGroup("Датчик влажности") {
            if let sensor = plant?.sensor {
                HStack(spacing: 12) {
                    Image(systemName: sensor.kind == .flora ? "sensor.fill"
                          : "homekit")
                        .font(Typography.settingRow)
                        .foregroundStyle(Palette.accent)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        // Своё имя датчику: два Flower Care в списке
                        // одинаковы, «У окна» и «Кухня» — нет.
                        TextField("Назвать", text: $sensorName)
                            .font(Typography.settingRow)
                            .foregroundStyle(Palette.ink)
                            .submitLabel(.done)
                            .onSubmit(renameSensor)
                            .onAppear { sensorName = sensor.name }
                            .onDisappear(perform: renameSensor)
                        Text(sensor.status ?? Lang.text("Ждём первых показаний…"))
                            .font(Typography.settingNote)
                            .foregroundStyle(Palette.secondaryText)
                            .contentTransition(.numericText())
                    }
                    Spacer(minLength: 8)
                    Button {
                        Sensors.shared.poll(plantID)
                        Feel.pick()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .accessibilityLabel("Обновить показания")
                }
                HStack(spacing: Metrics.actionGap) {
                    Button {
                        withAnimation(Motion.number) {
                            garden.mark(plantID, dry: true)
                        }
                        Feel.done()
                    } label: {
                        Text("Сейчас сухо")
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                    Button {
                        withAnimation(Motion.number) {
                            garden.mark(plantID, dry: false)
                        }
                        Feel.done()
                    } label: {
                        Text("Только что полил")
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                }
                .font(Typography.settingNote)
                .disabled(sensor.last == nil)
                Text("Отметьте, когда земля сухая и когда только что полита, — проценты растения встанут между метками.")
                    .font(Typography.settingNote)
                    .foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Button(role: .destructive) {
                    withAnimation(Motion.enter) {
                        garden.link(plantID, sensor: nil)
                    }
                    Feel.toss()
                } label: {
                    Label("Отключить датчик", systemImage: "xmark.circle")
                        .font(Typography.settingRow)
                }
            } else {
                Text("Датчик в горшке покажет настоящую влажность земли: Flower Care по Bluetooth или датчик из приложения «Дом».")
                    .font(Typography.settingNote)
                    .foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Button { linking = true } label: {
                    Label("Подключить датчик", systemImage: "sensor")
                        .font(Typography.settingRow)
                }
                .buttonStyle(.glass)
            }
        }
        .animation(Motion.enter, value: plant?.sensor)
    }

    // MARK: - Мелкий уход

    /// Опрыскивание, поворот к свету, протирка листьев — сроки выбором, как
    /// у пересадки. Срок вида, которого нет в списке, в список встаёт.
    private var errands: some View {
        SproutGroup("Дополнительный уход") {
            ForEach(Array(Duty.allCases.enumerated()), id: \.element) { item in
                if item.offset > 0 { SproutDivider() }
                errand(item.element)
            }
        }
    }

    private func errand(_ duty: Duty) -> some View {
        let every = duties[duty] ?? 0
        let choices = Array(Set(duty.choices + (every > 0 ? [every] : [])))
            .sorted()
        return HStack(spacing: 12) {
            Label {
                Text(duty.title)
                    .dataLines()
                    .minimumScaleFactor(0.85)
            } icon: {
                Image(systemName: duty.icon)
                    .foregroundStyle(Palette.accent)
            }
            .font(Typography.settingRow)
            .foregroundStyle(Palette.ink)
            Spacer(minLength: 8)
            Menu {
                Picker(duty.title, selection: Binding(
                    get: { duties[duty] ?? 0 },
                    set: { duties[duty] = $0 })) {
                    Text("Не напоминать").tag(0)
                    ForEach(choices, id: \.self) { days in
                        Text(Lang.format("Раз в %lld дней", days)).tag(days)
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(every > 0 ? Lang.format("Раз в %lld дней", every)
                         : Lang.text("Не напоминать"))
                        .font(Typography.settingRow)
                        .dataLines()
                    Image(systemName: "chevron.up.chevron.down")
                        .font(Typography.settingNote)
                }
                .foregroundStyle(Palette.accent)
                .fixedSize()
            }
        }
    }

    private func field(_ text: String) -> some View {
        HStack(spacing: 6) {
            Text(text)
                .font(Typography.settingRow)
                .dataLines()
            Image(systemName: "chevron.up.chevron.down")
                .font(Typography.settingNote)
        }
        .foregroundStyle(Palette.accent)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Черновик

    /// Новая комната из окошка — в списке сразу, хотя в саду её ещё нет.
    private var rooms: [String] {
        let names = garden.rooms.map(\.name)
        return names.contains(room) || room.isEmpty ? names : names + [room]
    }

    /// Обычный срок вписанного вида, если он не тот, что выбран.
    private var suggestion: Double? {
        guard let usual = Species.usual(for: species), usual != period
        else { return nil }
        return usual
    }

    private func usualLine(_ days: Double) -> String {
        Lang.format("Обычно для вида: %@", Species.periodPhrase(days))
    }

    /// Как новый срок ляжет на карточку — тем же счётом, что `tune`.
    private var forecast: String {
        guard var preview = plant else { return "" }
        preview.retime(period)
        return preview.wateringLabel
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var valid: Bool { !trimmedName.isEmpty }

    private var changed: Bool {
        guard let plant else { return false }
        return trimmedName != plant.name
            || species.trimmingCharacters(in: .whitespacesAndNewlines)
                != plant.species
            || period != plant.dryingDays
            || reminderChanged
            || room != (garden.roomName(of: plantID) ?? "")
            || feedDraft != plant.tending.feedEvery
            || repotDraft != plant.tending.repotEvery
            || Duty.allCases.contains { duty in
                (duties[duty] ?? 0) != Int((plant.tending.every(duty) ?? 0).rounded())
            }
    }

    private var feedDraft: Double? { feeds ? feedEvery : nil }

    private var reminderChanged: Bool {
        guard let reminderDraft, let plant else { return false }
        return reminderDraft != (plant.hushed != true)
    }

    /// Срок вида вроде «раз в 4 дня» не трогали — остаётся дробным, как был.
    private var dutyDrafts: [Duty: Double?] {
        var out: [Duty: Double?] = [:]
        for duty in Duty.allCases {
            let picked = duties[duty] ?? 0
            let old = plant?.tending.every(duty)
            if let old, Int(old.rounded()) == picked {
                out[duty] = old
            } else {
                out[duty] = picked > 0 ? Double(picked) : nil
            }
        }
        return out
    }

    /// Прежний срок в днях остаётся как был, если месяцы не трогали: иначе
    /// округление до месяцев считалось бы правкой.
    private var repotDraft: Double? {
        guard let months = repotMonths else { return nil }
        if let old = plant?.tending.repotEvery, Care.months(days: old) == months {
            return old
        }
        return Care.days(months: months)
    }

    private func load() {
        guard let plant else { return }
        name = plant.name
        species = plant.species
        room = garden.roomName(of: plantID) ?? ""
        period = plant.dryingDays
        let tending = plant.tending
        feeds = tending.feedEvery != nil
        feedEvery = tending.feedEvery ?? 21
        repotMonths = tending.repotEvery.map { Care.months(days: $0) }
        for duty in Duty.allCases {
            duties[duty] = Int((tending.every(duty) ?? 0).rounded())
        }
    }

    private func save() {
        guard valid else { return }
        typing = false
        let edited = changed
        withAnimation(Motion.number) {
            garden.tune(plantID, name: name, species: species,
                        dryingDays: period)
            garden.tend(plantID, feedEvery: feedDraft, repotEvery: repotDraft,
                        duties: dutyDrafts)
            garden.relocate(plantID, to: room)
            if reminderChanged, let reminderDraft {
                // RootView ставит расписание при уходе из приложения.
                garden.setHushed(!reminderDraft, for: [plantID])
            }
        }
        // Сменился вид — у своей модели по снимку сменился и чертёж:
        // пересобираем её, раз хозяин её заказывал. Не сменился — мастерская
        // скажет, что модель уже есть. У готовой модели вида собирать нечего.
        if let tuned = garden.plant(id: plantID), tuned.plan != nil {
            Workshop.order(tuned)
        }
        if edited { Feel.done() }
        dismiss()
    }
}
