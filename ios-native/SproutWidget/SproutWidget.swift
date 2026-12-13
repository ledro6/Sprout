import AppIntents
import SwiftUI
import UIKit
import WidgetKit

// Виджеты Sprout: «Кого полить» на экран «Домой» — с кнопкой «Полить» у
// каждого растения, — сводка на экран блокировки и «Сад на тумбочке» для
// режима ожидания. Сад читается из общей папки (`Store`), полив идёт через
// `WaterFromWidget` — ту же команду знает и приложение. Живые действия — в
// `LiveViews.swift`.

@main
struct SproutWidgets: WidgetBundle {
    var body: some Widget {
        #if !SPROUT_PERSONAL
        ThirstWidget()
        ThirstGlance()
        NightstandWidget()
        #endif
        RoundLive()
        TripLive()
    }
}

/// Растение в виджете — только то, что показать.
struct Sprig: Identifiable, Hashable {
    let id: String
    let name: String
    let room: String
    let moisture: Double
    let label: String
    let thumb: URL?
    /// Полить сегодня — тот же набор, что «Ждут воды» в приложении.
    var due = false
    /// Влажность посчитана, а не с датчика — «≈» у процента.
    var estimated = true

    var percent: String { MoistureStatus.percent(moisture, estimated: estimated) }

    var status: MoistureStatus { MoistureStatus(moisture: moisture) }
}

struct Glance: TimelineEntry {
    let date: Date
    /// От самого сухого.
    let sprigs: [Sprig]
    /// Сад на диске есть — приложение хоть раз открывали.
    let ready: Bool
    /// Тот же сад в порядке комнат — для грядки на тумбочке: горшки стоят на
    /// своих местах, а не перебегают, когда один обгонит другого.
    var garden: [Sprig] = []

    /// Кого полить сегодня — `MoistureStatus.needsWater`.
    var thirsty: [Sprig] { sprigs.filter(\.due) }

    static func now() -> Glance { ahead(from: .now, steps: 1)[0] }

    /// Сад сейчас и дальше, шаг за шагом: пока приложение закрыто, земля
    /// сохнет, и виджет проживает ночь сам — без приложения и без сети.
    static func ahead(from start: Date, steps: Int,
                      every step: TimeInterval = 1_800) -> [Glance] {
        guard let state = Store.read() else {
            return [Glance(date: start, sprigs: [], ready: false)]
        }
        // Сроки — с теми же поправками на время года и погоду, что в
        // приложении.
        Season.stretch = state.season ?? 1
        return (0 ..< max(steps, 1)).map { index in
            let date = start.addingTimeInterval(Double(index) * step)
            Climate.settle(state.climate, on: true, now: date)
            let garden = state.rooms(at: date).flatMap { room in
                room.plants.map { plant in
                    Sprig(id: plant.id, name: plant.name, room: room.name,
                          moisture: plant.moisture, label: plant.wateringLabel,
                          thumb: Store.thumb(for: plant),
                          due: plant.needsWaterToday,
                          estimated: plant.estimated)
                }
            }
            return Glance(date: date,
                          sprigs: garden.sorted { $0.moisture < $1.moisture },
                          ready: true, garden: garden)
        }
    }

    /// Для галереи виджетов: сада ещё может не быть, а показать виджет
    /// надо живым.
    static var sample: Glance {
        let sprigs = [
            Sprig(id: "a", name: Lang.text("Спатифиллум"), room: "",
                  moisture: 0.08,
                  label: MoistureStatus.nextWatering(
                      moisture: 0.08, period: 7, estimated: true),
                  thumb: nil, due: MoistureStatus.due(moisture: 0.08, period: 7)),
            Sprig(id: "b", name: Lang.text("Фиалка"), room: "",
                  moisture: 0.21,
                  label: MoistureStatus.nextWatering(
                      moisture: 0.21, period: 5, estimated: true),
                  thumb: nil, due: MoistureStatus.due(moisture: 0.21, period: 5)),
            Sprig(id: "c", name: Lang.text("Монстера"), room: "",
                  moisture: 0.64,
                  label: MoistureStatus.nextWatering(
                      moisture: 0.64, period: 9.4, estimated: true),
                  thumb: nil, due: MoistureStatus.due(moisture: 0.64, period: 9.4)),
            Sprig(id: "d", name: Lang.text("Кактус"), room: "",
                  moisture: 0.9,
                  label: MoistureStatus.nextWatering(
                      moisture: 0.9, period: 44, estimated: true),
                  thumb: nil, due: MoistureStatus.due(moisture: 0.9, period: 44)),
            Sprig(id: "e", name: Lang.text("Фикус"), room: "",
                  moisture: 0.47,
                  label: MoistureStatus.nextWatering(
                      moisture: 0.47, period: 8.5, estimated: true),
                  thumb: nil, due: MoistureStatus.due(moisture: 0.47, period: 8.5)),
        ]
        return Glance(date: .now, sprigs: sprigs.sorted { $0.moisture < $1.moisture },
                      ready: true, garden: sprigs)
    }
}

/// Земля сохнет и при закрытом приложении: на двенадцать часов вперёд,
/// каждые полчаса — свой кадр, потом виджет просит новые. Сад поменялся —
/// перерисовку зовёт само приложение, когда пишет сад, и полив из виджета.
struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Glance { .sample }

    func getSnapshot(in context: Context,
                     completion: @escaping (Glance) -> Void) {
        let now = Glance.now()
        completion(context.isPreview && now.sprigs.isEmpty ? .sample : now)
    }

    func getTimeline(in context: Context,
                     completion: @escaping (Timeline<Glance>) -> Void) {
        completion(Timeline(entries: Glance.ahead(from: .now, steps: 24),
                            policy: .atEnd))
    }
}

// MARK: - «Домой»

struct ThirstWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Thirst", provider: Provider()) { entry in
            ThirstView(entry: entry)
                .containerBackground(for: .widget) { Leafy() }
        }
        .configurationDisplayName("Кого полить")
        .description("Самые сухие растения и кнопка «Полить».")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct ThirstView: View {
    let entry: Glance

    @Environment(\.widgetFamily) private var family

    var body: some View {
        if !entry.ready {
            Blank(icon: "leaf", line: "Откройте Sprout — и сад появится здесь.")
        } else if entry.sprigs.isEmpty {
            Blank(icon: "leaf", line: "В саду пока пусто.")
        } else if entry.thirsty.isEmpty, family != .systemLarge {
            // Малый и средний показывают только тех, кому пора пить
            // (`MoistureStatus.needsWater`); некому — так и сказано.
            Blank(icon: "checkmark.circle", line: "Все политы")
        } else {
            switch family {
            case .systemSmall: small(entry.thirsty[0])
            case .systemMedium: medium
            default: large
            }
        }
    }

    private func small(_ sprig: Sprig) -> some View {
        ViewThatFits(in: .vertical) {
            card(sprig, side: 46, showDate: true)
            card(sprig, side: 32, showDate: true)
            card(sprig, side: 28, showDate: false)
            card(sprig, side: 0, showDate: false)
        }
    }

    private func card(_ sprig: Sprig, side: CGFloat, showDate: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                if side > 0 {
                    Thumb(url: sprig.thumb, side: side)
                    Spacer(minLength: 0)
                }
                Text(sprig.percent)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Tone.of(sprig.status))
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .contentTransition(.numericText())
            }
            Text(sprig.name)
                .font(.headline)
                .lineLimit(1)
                .privacySensitive()
            if showDate {
                Text(sprig.label)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            PourButton(sprig: sprig, wide: true)
        }
    }

    private var medium: some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(entry.thirsty.prefix(3)) { sprig in
                ViewThatFits(in: .vertical) {
                    column(sprig, side: 48)
                    column(sprig, side: 32)
                    column(sprig, side: 0)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func column(_ sprig: Sprig, side: CGFloat) -> some View {
        VStack(spacing: 4) {
            if side > 0 { Thumb(url: sprig.thumb, side: side) }
            Text(sprig.name)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .privacySensitive()
            Text(sprig.percent)
                .font(.title3.weight(.bold))
                .foregroundStyle(Tone.of(sprig.status))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
            PourButton(sprig: sprig, wide: false)
        }
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Кого полить", systemImage: "drop.fill")
                .font(.headline)
                .foregroundStyle(Tone.water)
            // WidgetKit вычитает поля до раскладки. Оставляем столько
            // целых строк, сколько вмещает остаток после заголовка.
            ViewThatFits(in: .vertical) {
                rows(6)
                rows(5)
                rows(4)
                rows(3)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func rows(_ count: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(entry.sprigs.prefix(count)) { sprig in
                HStack(spacing: 10) {
                    Thumb(url: sprig.thumb, side: 38)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(sprig.name)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        Text(sprig.room)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .privacySensitive()
                    Spacer(minLength: 4)
                    Text(sprig.percent)
                        .font(.headline)
                        .foregroundStyle(Tone.of(sprig.status))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .layoutPriority(1)
                        .contentTransition(.numericText())
                    PourButton(sprig: sprig, wide: false)
                }
            }
        }
    }
}

/// «Полить» — команда, а не переход: виджет поливает сам, приложение не
/// открывается.
private struct PourButton: View {
    let sprig: Sprig
    let wide: Bool

    var body: some View {
        // Влажную землю из виджета не льём: подтвердить здесь нечем, а
        // лишний полив вреден, — см. `Garden.water`. Кнопки нет вовсе.
        if sprig.status != .wet { button }
    }

    private var button: some View {
        Button(intent: WaterFromWidget(plant: sprig.id)) {
            if wide {
                Label("Полить", systemImage: "drop.fill")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
            } else {
                Image(systemName: "drop.fill")
                    .font(.caption.weight(.semibold))
                    .accessibilityLabel(Lang.format("Полить %@", sprig.name))
            }
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .tint(Tone.fill)
    }
}

private struct Thumb: View {
    let url: URL?
    let side: CGFloat

    var body: some View {
        Group {
            if let url, let image = UIImage(contentsOfFile: url.path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "leaf.fill")
                    .font(.system(size: side * 0.42))
                    .foregroundStyle(Tone.leaf)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Tone.leaf.opacity(0.15))
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: side * 0.28,
                                    style: .continuous))
        .accessibilityHidden(true)
        .privacySensitive()
    }
}

struct Blank: View {
    let icon: String
    let line: LocalizedStringKey

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(Tone.leaf)
            Text(line)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Фон — светлая зелень сверху, как узор приложения, и системный цвет:
/// в тёмной теме и на тонированном экране «Домой» он подстраивается сам.
struct Leafy: View {
    var body: some View {
        ZStack {
            Color(.systemBackground)
            LinearGradient(colors: [Tone.leaf.opacity(0.16), .clear],
                           startPoint: .top, endPoint: .bottom)
        }
    }
}

/// Цвета виджетов — из той же таблицы, что у приложения (`Legible`): там
/// их контраст проверяет модель.
enum Tone {
    /// Вода текстом и значками.
    static let water = inked(Legible.wet)
    static let leaf = inked(Legible.ok)

    /// Заливка кнопки «Полить» — белая надпись на ней читается в обеих темах.
    static let fill = inked(Legible.accentFill)

    /// Статус — из общего движка (`MoistureStatus`), цвета — из таблицы
    /// `Legible`: не системные оранжевый и красный — на белом они бледнее
    /// нужного.
    static func of(_ status: MoistureStatus) -> Color {
        switch status.tone {
        case .warn: inked(Legible.soon)
        case .alarm: inked(Legible.urgent)
        case .water, .green, .secondary: .primary
        }
    }
}

/// Цвет из таблицы модели.
func inked(_ paint: Paint) -> Color {
    Color(red: paint.red / 255, green: paint.green / 255,
          blue: paint.blue / 255, opacity: paint.alpha)
}

/// Пара из таблицы — по теме.
func inked(_ pair: Legible.Pair) -> Color {
    Color(UIColor { traits in
        UIColor(inked(traits.userInterfaceStyle == .dark
                      ? pair.dark : pair.light))
    })
}

// MARK: - Экран блокировки

struct ThirstGlance: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ThirstGlance", provider: Provider()) { entry in
            GlanceView(entry: entry)
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("Кто хочет пить")
        .description("Сколько растений просят воды и кто первый.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular,
                            .accessoryInline])
    }
}

struct GlanceView: View {
    let entry: Glance

    @Environment(\.widgetFamily) private var family

    var body: some View {
        if !entry.ready || entry.sprigs.isEmpty {
            let line = entry.ready ? Lang.text("В саду пока пусто.")
                : Lang.text("Откройте Sprout — и сад появится здесь.")
            if family == .accessoryCircular {
                Image(systemName: "leaf")
                    .accessibilityLabel(line)
            } else {
                Label(line, systemImage: "leaf")
                    .lineLimit(family == .accessoryInline ? 1 : 2)
                    .minimumScaleFactor(0.75)
            }
        } else {
            summary
        }
    }

    @ViewBuilder private var summary: some View {
        switch family {
        case .accessoryCircular: circular
        case .accessoryInline: inline
        default: rectangular
        }
    }

    /// Шкала — влажность самого сухого, число — сколько просят воды.
    private var circular: some View {
        Gauge(value: entry.sprigs.first?.moisture ?? 1) {
            Image(systemName: "drop.fill")
        } currentValueLabel: {
            Text(entry.thirsty.count.formatted())
        }
        .gaugeStyle(.accessoryCircular)
        .accessibilityLabel(Lang.format("Полить: %lld", entry.thirsty.count))
    }

    private var inline: some View {
        Label(entry.thirsty.isEmpty ? Lang.text("Все политы")
              : Lang.format("Полить: %lld", entry.thirsty.count),
              systemImage: "drop.fill")
    }

    private var rectangular: some View {
        ViewThatFits(in: .vertical) {
            summaryRows(2, showMore: true)
            summaryRows(2, showMore: false)
            summaryRows(1, showMore: false)
            inline
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func summaryRows(_ count: Int, showMore: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(entry.thirsty.isEmpty ? Lang.text("Кого полить")
                  : Lang.format("Полить: %lld", entry.thirsty.count),
                  systemImage: "drop.fill")
                .font(.headline)
                .widgetAccentable()
            if entry.thirsty.isEmpty {
                Text("Все политы")
                    .font(.caption)
            } else {
                ForEach(entry.thirsty.prefix(count)) { sprig in
                    Text(Lang.format("%1$@ · %2$@", sprig.name, sprig.percent))
                        .font(.caption)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .privacySensitive()
                }
                if showMore && entry.thirsty.count > 2 {
                    Text(Lang.format("и ещё %@", Lang.format("%lld растений",
                                                             entry.thirsty.count - 2)))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
