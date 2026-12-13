import SwiftUI
import WidgetKit

// Sprout на циферблате: сколько растений просят воды и кто первый. Сад —
// тот, что часам прислал телефон (`Wrist`); перерисовку зовёт приложение
// на часах, когда получает сад или поливает.

@main
struct SproutWatchWidgets: WidgetBundle {
    var body: some Widget {
        ThirstComplication()
    }
}

struct WristEntry: TimelineEntry {
    let date: Date
    let wrist: Wrist?

    var thirsty: [Wrist.Pot] { wrist?.thirsty ?? [] }

    /// Самый сухой — его влажность на шкале.
    var driest: Wrist.Pot? { wrist?.pots.first }

    static func now() -> WristEntry {
        let now = Date()
        return WristEntry(date: now, wrist: Wrist.read()?.projected(at: now))
    }

    /// Для галереи циферблатов: сада ещё может не быть.
    static var sample: WristEntry {
        WristEntry(date: .now, wrist: Wrist(pots: [
            Wrist.Pot(id: "a", name: Lang.text("Спатифиллум"), room: "",
                      moisture: 0.12, period: 7),
            Wrist.Pot(id: "b", name: Lang.text("Фиалка"), room: "",
                      moisture: 0.31, period: 4),
            Wrist.Pot(id: "c", name: Lang.text("Монстера"), room: "",
                      moisture: 0.7, period: 9),
        ], sent: .now))
    }
}

struct WristProvider: TimelineProvider {
    func placeholder(in context: Context) -> WristEntry { .sample }

    func getSnapshot(in context: Context,
                     completion: @escaping (WristEntry) -> Void) {
        let now = WristEntry.now()
        completion(context.isPreview && now.wrist == nil ? .sample : now)
    }

    func getTimeline(in context: Context,
                     completion: @escaping (Timeline<WristEntry>) -> Void) {
        let now = Date()
        #if SPROUT_PERSONAL
        completion(Timeline(entries: [WristEntry(date: now, wrist: nil)], policy: .never))
        #else
        guard let wrist = Wrist.read() else {
            completion(Timeline(entries: [WristEntry(date: now, wrist: nil)],
                                policy: .after(now.addingTimeInterval(3600))))
            return
        }
        // Одно чтение на двенадцать часов. В том числе когда iPhone далеко.
        let entries = (0...24).map { step in
            let date = now.addingTimeInterval(Double(step) * 1800)
            return WristEntry(date: date, wrist: wrist.projected(at: date))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
        #endif
    }
}

struct ThirstComplication: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WristThirst", provider: WristProvider()) {
            entry in
            ComplicationView(entry: entry)
                .containerBackground(for: .widget) { Color.clear }
        }
        #if SPROUT_PERSONAL
        .configurationDisplayName("Sprout")
        .description("Кого полить")
        #else
        .configurationDisplayName("Кто хочет пить")
        .description("Сколько растений просят воды и кто первый.")
        #endif
        .supportedFamilies([.accessoryCircular, .accessoryCorner,
                            .accessoryRectangular, .accessoryInline])
    }
}

struct ComplicationView: View {
    let entry: WristEntry

    @Environment(\.widgetFamily) private var family

    /// Тёмная половина таблицы приложения (`Legible`): циферблат тёмный.
    private static let water = Color(red: Legible.wet.dark.red / 255,
                                     green: Legible.wet.dark.green / 255,
                                     blue: Legible.wet.dark.blue / 255)

    /// «Просят воды: 3» или «Все политы».
    private var line: String {
        guard let wrist = entry.wrist else {
            return Lang.text("Откройте Sprout — и сад появится здесь.")
        }
        if wrist.pots.isEmpty { return Lang.text("В саду пока пусто.") }
        return entry.thirsty.isEmpty ? Lang.text("Всё в порядке")
            : Lang.format("Просят воды: %lld", entry.thirsty.count)
    }

    var body: some View {
        #if SPROUT_PERSONAL
        // Без App Groups расширение не видит файл приложения. Нажатие на
        // компликацию по умолчанию открывает Sprout на часах.
        if family == .accessoryCircular || family == .accessoryCorner {
            Image(systemName: "leaf.fill")
                .widgetAccentable()
                .accessibilityLabel("Sprout")
        } else {
            Label("Sprout", systemImage: "leaf.fill")
        }
        #else
        switch family {
        case .accessoryCircular: circular
        case .accessoryCorner: corner
        case .accessoryInline: inline
        default: rectangular
        }
        #endif
    }

    /// Шкала — влажность самого сухого, число — сколько просят воды.
    private var circular: some View {
        Gauge(value: entry.driest?.moisture ?? 1) {
            Image(systemName: "drop.fill")
        } currentValueLabel: {
            if entry.driest == nil {
                Image(systemName: "leaf")
            } else {
                Text(entry.thirsty.count.formatted())
            }
        }
        .gaugeStyle(.accessoryCircular)
        .tint(Self.water)
        .accessibilityLabel(line)
    }

    private var corner: some View {
        Image(systemName: "drop.fill")
            .font(.title2)
            .foregroundStyle(Self.water)
            .widgetAccentable()
            .widgetLabel {
                Text(line)
            }
    }

    private var inline: some View {
        Label(line, systemImage: "drop.fill")
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label("Кого полить", systemImage: "drop.fill")
                .font(.headline)
                .foregroundStyle(Self.water)
                .widgetAccentable()
            if entry.wrist == nil {
                Text("Откройте Sprout — и сад появится здесь.")
                    .font(.caption2)
                    .lineLimit(2)
            } else if entry.thirsty.isEmpty {
                Text(line)
                    .font(.caption)
            } else {
                ForEach(entry.thirsty.prefix(2)) { pot in
                    Text(Lang.format("%1$@ · %2$@", pot.name,
                                     MoistureStatus.percent(
                                         pot.moisture,
                                         estimated: pot.estimated)))
                        .font(.caption)
                        .lineLimit(1)
                        .privacySensitive()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
