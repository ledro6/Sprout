import SwiftUI
import UIKit

/// Настройки. Не `Form`, а те же стеклянные плашки, что везде: серые списки
/// iOS читались бы здесь чужими. Панель сверху при этом системная.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss

    /// Не в окружении: настройки читает и фон изнутри замыкания холста. См.
    /// `Settings`.
    private let settings = Settings.shared

    /// Уведомления запрещены в настройках телефона — надо сказать, где это
    /// чинится.
    @State private var denied = false

    /// То же — с Календарём.
    @State private var closedCalendar = false

    private let lock = Lock.shared

    /// Знакомство ещё раз — то же, что при первом запуске.
    @State private var touring = false

    @State private var tileSpots = Spots()
    @State private var patternSpots = Spots()
    @State private var waveSpots = Spots()

    var body: some View {
        NavigationStack {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: Metrics.groupGap) {
                        look
                            .hintSpot(.settingsLook)
                        backdrop
                            .hintSpot(.settingsBackdrop)
                        feel
                        watering
                            .hintSpot(.settingsWatering)
                        protection
                        intelligence
                        GardenTransfer()
                        DataGroup()
                        about
                            .hintSpot(.settingsAbout)
                    }
                    .frame(maxWidth: Metrics.readingWidth)
                    .padding(.horizontal, Metrics.contentMargin)
                    .padding(.top, 4)
                    .padding(.bottom, 40)
                }
                .background { SproutBackground() }
                .walk(.settings, scroll: reader)
                // Свои цвета — новые подсказки: один раз и тем, кто уже
                // знаком с настройками.
                .walk(.hues, scroll: reader)
            }
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.large)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .sproutSettledEdge()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово", role: .confirm) { dismiss() }
                }
            }
        }
        // Вдруг Face ID настроили, пока приложение было открыто.
        .onAppear { lock.refresh() }
        .alert("Уведомления выключены", isPresented: $denied) {
            Button("Открыть настройки") { openSystemSettings() }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Их включают в настройках телефона: Sprout → Уведомления.")
        }
        .alert("Календарь закрыт", isPresented: $closedCalendar) {
            Button("Открыть настройки") { openSystemSettings() }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Полный доступ дают в настройках телефона: Sprout → Календари.")
        }
        .fullScreenCover(isPresented: $touring) { TourView() }
    }

    // MARK: - Оформление

    private var look: some View {
        SproutGroup("Оформление") {
            SproutBlock("Тема") {
                Picker("Тема", selection: Binding(get: { settings.theme },
                                                  set: { settings.theme = $0 })) {
                    ForEach(Settings.Theme.allCases) { theme in
                        Text(theme.short).tag(theme)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                // `UISegmentedControl` сам не отзывается, в отличие от
                // переключателя и меню.
                .onChange(of: settings.theme) { _, _ in Feel.pick() }
            }

            SproutDivider()

            SproutBlock("Цвет узора") {
                HueRow(current: settings.patternHue, layer: .pattern,
                       spots: patternSpots,
                       pick: { hue, spot in
                           // Прежний цвет берём до смены настройки:
                           // перекраска идёт из кружка, по которому попал
                           // палец.
                           Feel.pick()
                           Repaint.shared.begin(base: settings.patternHue,
                                                wave: settings.waveHue,
                                                to: hue,
                                                toWave: settings.waveHue,
                                                from: CGPoint(x: spot.midX,
                                                              y: spot.midY))
                           settings.patternHue = hue
                       },
                       remove: { removeOwn($0, at: $1, from: .pattern) },
                       hints: true)
            }
            .disabled(!settings.pattern)

            SproutDivider()

            SproutBlock("Цвет волны", term: .wave) {
                // Палитра — только когда цвет волны свой: «Как узор» не
                // просит выбирать то, что берётся с узора.
                Picker("Цвет волны", selection: Binding(
                    get: { settings.waveLikePattern },
                    set: { settings.waveLikePattern = $0 })) {
                    Text("Как узор").tag(true)
                    Text("Свой цвет").tag(false)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .onChange(of: settings.waveLikePattern) { _, _ in Feel.pick() }
                if !settings.waveLikePattern {
                HueRow(current: settings.waveHue, layer: .wave,
                       spots: waveSpots,
                       pick: { hue, spot in
                           // Цвет волны виден только волной — пускаем её из
                           // кружка. В очередь: второй кружок дождётся
                           // первой волны.
                           settings.waveHue = hue
                           Cheer.shared.queue(from: spot)
                           Feel.pick()
                       },
                       remove: { removeOwn($0, at: $1, from: .wave) })
                }
            }
        }
    }

    /// Убрали свой цвет из ряда узора или волны. Был им окрашен тот, чей это
    /// ряд, — он возвращается к цвету по умолчанию, перекраской от убранного
    /// кружка.
    private func removeOwn(_ colour: Channels, at spot: CGRect,
                           from layer: HueLayer) {
        func uses(_ hue: Hue) -> Bool {
            if case .own(let used) = hue { return Hue.same(used, colour) }
            return false
        }
        let pattern = layer == .pattern && uses(settings.patternHue)
            ? Hue.pattern : settings.patternHue
        let wave = layer == .wave && uses(settings.waveHue)
            ? Hue.wave : settings.waveHue
        if pattern != settings.patternHue || wave != settings.waveHue {
            Repaint.shared.begin(base: settings.patternHue,
                                 wave: settings.waveHue,
                                 to: pattern, toWave: wave,
                                 from: CGPoint(x: spot.midX, y: spot.midY))
        }
        settings.remove(own: colour, from: layer)
        Feel.toss()
    }

    // MARK: - Фон

    /// Подпись под «Узор на фоне» — по состоянию переключателя: включён —
    /// что настраивается ниже, выключен — почему ниже всё погасло.
    private var patternNote: LocalizedStringKey {
        LocalizedStringKey(settings.pattern
            ? Lang.text("Фигурки на фоне. Их цвет и движение — ниже.")
            : Lang.text("Фон ровным цветом. Настройки узора ниже выключены."))
    }

    private var backdrop: some View {
        SproutGroup("Фон") {
            // Узор можно убрать совсем — всё, что про узор, ниже гаснет.
            switchRow("Узор на фоне",
                      note: patternNote,
                      isOn: Binding(
                          get: { settings.pattern },
                          set: { on in
                              withAnimation(Motion.appear) {
                                  settings.pattern = on
                              }
                              Feel.pick()
                          }))

            SproutDivider()

            SproutBlock("Фигурки", note: "Хотя бы одна остаётся.") {
                pieces
            }
            .disabled(!settings.pattern)

            SproutDivider()

            switchRow("Узор по времени года", term: .motif, isOn: Binding(
                get: { settings.seasonalPattern },
                set: { dress($0) }))
                .disabled(!settings.pattern)

            SproutDivider()

            switchRow("Узор движется при наклоне", term: .parallax, isOn: Binding(
                get: { settings.parallax },
                set: { settings.parallax = $0 }))
                .disabled(!settings.pattern)

            SproutDivider()

            // Разъезд живёт внутри параллакса и гаснет вместе с ним.
            switchRow("Фигурки плывут порознь", term: .sway, isOn: Binding(
                get: { settings.sway },
                set: { settings.sway = $0 }))
                .disabled(!settings.parallax || !settings.pattern)

            SproutDivider()

            switchRow("Экономить заряд",
                      hint: saverNote,
                      isOn: Binding(
                          get: { settings.saver },
                          set: {
                              settings.saver = $0
                              Power.shared.refresh()
                          }))
        }
    }

    /// Сам по себе режим включается при энергосбережении и нагреве — так и
    /// пишем, чтобы замерший узор не казался поломкой.
    private var saverNote: String {
        if !settings.saver, Power.shared.lowPower {
            return Lang.text("Сейчас включён сам: телефон в режиме энергосбережения.")
        }
        if !settings.saver, Power.shared.hot {
            return Lang.text("Сейчас включён сам: телефон нагрелся.")
        }
        return Lang.text("Узор не ездит за наклоном, небо и ореолы замирают. При энергосбережении и нагреве — само.")
    }

    /// Снежинки, листья или гирлянда приходят и уходят той же волной, что
    /// фигурки, — полосой сверху вниз, как падает снег: клетки у
    /// переключателя нет.
    private func dress(_ on: Bool) {
        let chosen = settings.chosen
        settings.seasonalPattern = on
        guard let before = Festive.shared.settle(on: on) else { return }
        let after = Festive.shared.motif
        guard before.dress(chosen) != after.dress(chosen) else { return }
        Launch.shared.reshape(from: before.dress(chosen),
                              to: after.dress(chosen),
                              front: .sweep(Double.pi / 2))
    }

    // MARK: - Звук и вибрация

    private var feel: some View {
        SproutGroup("Звук и вибрация") {
            // Включили — сразу слышно, как звучит.
            switchRow("Звуки", isOn: Binding(
                get: { settings.sounds },
                set: {
                    settings.sounds = $0
                    if $0 { Chime.pour.play() }
                }))

            SproutDivider()

            SproutBlock("Сила вибрации") {
                HStack(spacing: 12) {
                    // Отпустили — проба в руку уже новой силы; по дороге
                    // щелчок на каждом десятке.
                    Slider(value: Binding(
                        get: { settings.hapticStrength },
                        set: { settings.hapticStrength = $0 }),
                           in: 0 ... 1, step: 0.05,
                           onEditingChanged: { editing in
                        if !editing { Feel.sample() }
                    })
                    .accessibilityLabel("Сила вибрации")
                    .accessibilityValue(percent)
                    Text(percent)
                        .font(Typography.settingRow)
                        .monospacedDigit()
                        .foregroundStyle(Palette.ink)
                        .contentTransition(.numericText())
                        .frame(width: Metrics.percentWidth, alignment: .trailing)
                        .accessibilityHidden(true)
                }
                .animation(Motion.number, value: settings.hapticStrength)
                .onChange(of: Int(settings.hapticStrength * 10)) { _, _ in
                    Feel.pick()
                }
            }
        }
    }

    private var percent: String {
        Lang.format("%lld%%", Int((settings.hapticStrength * 100).rounded()))
    }

    /// Строка с переключателем. Подпись спрятана у самого переключателя, но
    /// нужна VoiceOver. Непонятное слово — со своим «?».
    /// `hint` — пояснение, собранное на ходу, а не строкой каталога.
    private func switchRow(_ title: LocalizedStringKey,
                           term: Term? = nil,
                           note: LocalizedStringKey? = nil,
                           hint: String? = nil,
                           isOn: Binding<Bool>) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(Typography.settingRow)
                        .foregroundStyle(Palette.ink)
                    if let term { TermHint(term) }
                }
                if let note {
                    Text(note)
                        .font(Typography.settingNote)
                        .foregroundStyle(Palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let hint {
                    Text(hint)
                        .font(Typography.settingNote)
                        .foregroundStyle(Palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                }
            }
            Spacer(minLength: 0)
            Toggle(title, isOn: isOn)
                .labelsHidden()
        }
    }

    private static let shapeNames = [Lang.text("Росток"), Lang.text("Капля"),
                                     Lang.text("Цветок"), Lang.text("Горшок")]

    /// Выключенная фигурка остаётся на месте приглушённой: иначе кнопки
    /// перескакивали бы под пальцем.
    private var pieces: some View {
        HStack(spacing: 8) {
            ForEach(0 ..< Settings.shapeCount, id: \.self) { index in
                let on = settings.shapes.contains(index)
                Button {
                    // Узор меняется волной из этой клетки; убрали фигурку —
                    // волна сбегается в неё. Наборы — с фигуркой времени
                    // года: иначе после волны она появлялась бы скачком.
                    let motif = Festive.shared.motif
                    let before = motif.dress(settings.chosen)
                    var changed = false
                    withAnimation(Motion.pill) {
                        changed = settings.toggle(shape: index)
                    }
                    guard changed else { return }
                    Feel.pick()
                    let spot = tileSpots.rect(index)
                    Launch.shared.reshape(
                        from: before, to: motif.dress(settings.chosen),
                        front: on
                            ? .collapse(CGPoint(x: spot.midX, y: spot.midY))
                            : .point(CGPoint(x: spot.midX, y: spot.midY)))
                } label: {
                    SproutPiece(index: index)
                        .fill(on ? Palette.swatch(settings.patternHue)
                              : Palette.ink.opacity(Metrics.pieceOff))
                        .frame(height: Metrics.pieceTile)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background {
                            RoundedRectangle(cornerRadius: 16,
                                             style: .continuous)
                                .fill(on ? Palette.accent.opacity(0.14)
                                      : .clear)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Self.shapeNames[index])
                .accessibilityAddTraits(on ? .isSelected : [])
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) }
                    action: { tileSpots.put($0, at: index) }
            }
        }
    }

    // MARK: - Полив

    private var watering: some View {
        SproutGroup("Полив") {
            switchRow("Учитывать время года", term: .seasons, isOn: Binding(
                get: { settings.seasons },
                set: { settings.seasons = $0 }))

            SproutDivider()

            if Weatherman.available {
                switchRow("Учитывать погоду", term: .weather, isOn: Binding(
                    get: { settings.weather },
                    set: { want(weather: $0) }))

                if settings.weather {
                    WeatherLine()
                        .transition(.blurReplace)
                }

                SproutDivider()
            }

            switchRow("Напоминать о поливе", term: .reminders,
                      note: "Утром — кого пора полить. Сразу после включения система спросит разрешение.",
                      isOn: Binding(
                get: { settings.reminders },
                set: { want(reminders: $0) }))

            if settings.reminders {
                ReminderTimes()
                    .transition(.blurReplace)
            }

            SproutDivider()

            switchRow("Сроки в Календаре", term: .agenda, isOn: Binding(
                get: { settings.calendar },
                set: { want(calendar: $0) }))

            // Метки на горшках — только когда NFC в сборке включён.
            if Tags.ready {
                SproutDivider()
                SproutBlock("Полив по метке",
                            note: "Когда iPhone приложили к метке на горшке.") {
                    Picker("Полив по метке", selection: Binding(
                        get: { settings.tagPour },
                        set: { settings.tagPour = $0 })) {
                        ForEach(PotTag.Pour.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .onChange(of: settings.tagPour) { _, _ in Feel.pick() }
                }
            }
        }
        .animation(Motion.enter, value: settings.reminders)
        .animation(Motion.enter, value: settings.weather)
    }

    /// Погода — место спрашивается при включении, не раньше: спрошенное
    /// без повода чаще получает отказ.
    private func want(weather on: Bool) {
        settings.weather = on
        guard on else {
            Climate.settle(nil, on: false)
            return
        }
        Task { await Weatherman.shared.refresh(force: true) }
    }

    /// Доступ к Календарю — как и уведомления, когда попросили. Включили —
    /// план сразу появляется в Календаре; выключили — свой календарь
    /// уходит целиком.
    private func want(calendar on: Bool) {
        guard on else {
            settings.calendar = false
            CalendarSync.shared.remove()
            return
        }
        Task { @MainActor in
            if await CalendarSync.shared.ask() {
                settings.calendar = true
                CalendarSync.shared.sync(Garden.shared.rooms)
            } else {
                closedCalendar = true
            }
        }
    }

    /// Разрешение спрашиваем здесь, когда попросили напоминать: спрошенное
    /// при запуске чаще получает отказ, а отказ уже не переспросить.
    private func want(reminders on: Bool) {
        guard on else {
            settings.reminders = false
            Notifier.clear()
            return
        }
        Task { @MainActor in
            if await Notifier.ask() {
                settings.reminders = true
            } else {
                denied = true
            }
        }
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else {
            return
        }
        UIApplication.shared.open(url)
    }

    // MARK: - Защита

    /// Каждая ИИ-функция — отдельно. Телефону без Apple Intelligence или с
    /// выключенной ею выключатели погашены, а под каждым — причина из
    /// `Muse.reason`. Разбор снимка правилами работает всегда.
    private var intelligence: some View {
        SproutGroup("Apple Intelligence") {
            aiRow(LocalizedStringKey(Lang.key("Спросить сад")), isOn: Binding(
                get: { settings.aiAsk },
                set: { settings.aiAsk = $0 }))

            SproutDivider()

            aiRow(LocalizedStringKey(Lang.key("Совет словами по снимку")), isOn: Binding(
                get: { settings.aiAdvice },
                set: { settings.aiAdvice = $0 }))

            SproutDivider()

            aiRow(LocalizedStringKey(Lang.key("Клички растениям")), isOn: Binding(
                get: { settings.aiNames },
                set: { settings.aiNames = $0 }))
        }
    }

    /// Выключатель ИИ-функции: погашен, пока модель не отвечает, и тогда
    /// под ним — причина. `Offer` обновляет её, когда пользователь включит
    /// Apple Intelligence.
    private func aiRow(_ title: LocalizedStringKey,
                       isOn: Binding<Bool>) -> some View {
        let reason = Muse.reason(for: Offer.shared.state)
        return switchRow(title,
                         note: reason.map { LocalizedStringKey($0) },
                         isOn: isOn)
            .disabled(reason != nil)
    }

    private var protection: some View {
        SproutGroup("Защита") {
            switchRow("Запирать приложение", term: .lock,
                      note: lock.ready ? nil
                          : "На телефоне нет ни Face ID, ни код-пароля.",
                      isOn: Binding(get: { lock.on }, set: { lock.on = $0 }))
                .disabled(!lock.ready)

            if lock.on {
                SproutDivider()
                    .transition(.opacity)
                // Замок висит над корнем, а лист — над ним: сначала лист
                // уходит.
                Button {
                    lock.close()
                    dismiss()
                } label: {
                    SproutLink("Запереть сейчас", icon: "lock.fill")
                }
                .buttonStyle(.plain)
                .transition(.blurReplace)
            }
        }
        .animation(Motion.enter, value: lock.on)
    }

    // MARK: - О приложении

    private var about: some View {
        SproutGroup("О приложении") {
            switchRow("Подсказки",
                      note: settings.hints ? nil
                          : "Подсказки на экранах не показываются. Вернуть — переключателем.",
                      isOn: Binding(
                          get: { settings.hints },
                          set: { settings.hints = $0 }))

            SproutDivider()

            Button { touring = true } label: {
                SproutLink("Как пользоваться", icon: "hand.tap")
            }
            .buttonStyle(.plain)

            SproutDivider()

            NavigationLink { GlossaryView() } label: {
                SproutLink("Словарик", icon: "character.book.closed")
            }
            .buttonStyle(.plain)

            SproutDivider()

            // Все экраны снова подскажут при заходе; этот — сразу, чтобы
            // было видно, что сработало.
            Button {
                settings.rewalk()
                Coach.shared.start(.settings)
            } label: {
                SproutLink("Показать подсказки снова", icon: "lightbulb")
            }
            .buttonStyle(.plain)
            .disabled(!settings.hints)

            SproutDivider()

            NavigationLink { PrivacyView() } label: {
                SproutLink("Политика конфиденциальности",
                             icon: "checkmark.shield")
            }
            .buttonStyle(.plain)

            SproutDivider()

            NavigationLink { AboutView() } label: {
                SproutLink("Сведения о приложении", icon: "info.circle")
            }
            .buttonStyle(.plain)

            SproutDivider()

            // Только на телефоне и только для самопроверки: ничего не
            // отправляется, см. `Journal`.
            switchRow("Журнал событий для самопроверки",
                      note: "Что нажимали и сколько раз — без фото, кличек и мест. Только на этом телефоне.",
                      isOn: Binding(
                          get: { Journal.shared.enabled },
                          set: { Journal.shared.enabled = $0 }))

            SproutDivider()

            NavigationLink { JournalView() } label: {
                SproutLink("Журнал событий", icon: "list.bullet.rectangle")
            }
            .buttonStyle(.plain)
        }
    }
}
