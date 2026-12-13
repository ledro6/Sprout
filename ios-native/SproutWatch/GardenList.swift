import SwiftUI

/// Кого полить — все растения сада от самого сухого, у каждого кольцо
/// влажности цвета его тени. Нажатие — растение и кнопка «Полить».
struct GardenList: View {
    private let band = Wristband.shared
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 900)) { tick in
                content(band.wrist?.projected(at: tick.date))
            }
            .navigationTitle("Кого полить")
            .navigationDestination(for: String.self) { id in
                PotPage(id: id)
            }
        }
        .onChange(of: phase) { _, phase in
            if phase == .active { band.refresh() }
        }
    }

    @ViewBuilder
    private func content(_ snapshot: Wrist?) -> some View {
        if let wrist = snapshot, !wrist.pots.isEmpty {
            List {
                if wrist.thirsty.isEmpty {
                    Label("Всё в порядке", systemImage: "checkmark.circle.fill")
                        .font(.headline)
                        .foregroundStyle(WristTone.done)
                        .listRowBackground(Color.clear)
                }
                ForEach(wrist.pots) { pot in
                    NavigationLink(value: pot.id) {
                        PotRow(pot: pot)
                    }
                }
            }
            .animation(reduceMotion ? nil : .smooth, value: wrist.pots.map(\.id))
        } else {
            ScrollView {
                VStack(spacing: 10) {
                    Image(systemName: "leaf.fill")
                        .font(.title2)
                        .foregroundStyle(WristTone.done)
                    Text(snapshot == nil ? Lang.text("Откройте Sprout — и сад появится здесь.")
                         : Lang.text("В саду пока пусто."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    if snapshot == nil {
                        Button("Повторить") { band.refresh() }
                    }
                }
                .padding()
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.center, for: .alignment)
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

/// Строка списка: кольцо с процентом, кличка и комната.
private struct PotRow: View {
    let pot: Wrist.Pot

    var body: some View {
        HStack(spacing: 10) {
            Dial(moisture: pot.moisture, width: 4) {
                Text(pot.percent.formatted())
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(pot.percent)))
            }
            .frame(width: 38, height: 38)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Lang.format("Влажность %@",
                MoistureStatus.percent(pot.moisture, estimated: pot.estimated)))
            VStack(alignment: .leading, spacing: 1) {
                Text(pot.name)
                    .font(.headline)
                    .lineLimit(1)
                Text(pot.room)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

/// Растение крупно: кольцо влажности, срок и «Полить». Полили — кольцо
/// наливается пружиной, часы отвечают стуком; кнопку жмёт и двойное касание
/// пальцами.
private struct PotPage: View {
    let id: String

    private let band = Wristband.shared

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss
    @State private var poured = 0

    /// Земля ещё влажная — переспросить, как на телефоне.
    @State private var asking = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 900)) { tick in
            content(band.wrist?.projected(at: tick.date).pots.first { $0.id == id })
        }
    }

    @ViewBuilder
    private func content(_ current: Wrist.Pot?) -> some View {
        if let pot = current {
            ScrollView {
                VStack(spacing: 8) {
                    Dial(moisture: pot.moisture, width: 9) {
                        VStack(spacing: 0) {
                            Text(MoistureStatus.percent(
                                pot.moisture, estimated: pot.estimated))
                                .font(.system(size: 26, weight: .bold,
                                              design: .rounded))
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                                .monospacedDigit()
                                .contentTransition(.numericText(
                                    value: Double(pot.percent)))
                            Image(systemName: "drop.fill")
                                .font(.caption2)
                                .foregroundStyle(WristTone.water)
                        }
                    }
                    .frame(width: 112, height: 112)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Lang.format("Влажность %@",
                        MoistureStatus.percent(pot.moisture, estimated: pot.estimated)))
                    .animation(reduceMotion ? nil : .spring(duration: 0.9, bounce: 0.3),
                               value: pot.moisture)
                    Text(pot.room)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(pot.label)
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .contentTransition(.opacity)
                    Button {
                        if pot.wet {
                            asking = true
                        } else if band.water(pot.id) {
                            poured += 1
                        }
                    } label: {
                        Label("Полить", systemImage: "drop.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(WristTone.fill)
                    .disabled(pot.moisture >= 0.99)
                    .handGestureShortcut(.primaryAction)
                    .padding(.top, 4)
                }
            }
            .navigationTitle(pot.name)
            .sensoryFeedback(.success, trigger: poured)
            .confirmationDialog(
                Text(Lang.format("Земля ещё влажная (%@)", MoistureStatus.percent(
                    pot.moisture, estimated: pot.estimated))),
                isPresented: $asking, titleVisibility: .visible) {
                Button("Всё равно полить") {
                    if band.water(pot.id, anyway: true) { poured += 1 }
                }
                Button("Отмена", role: .cancel) {}
            } message: {
                Text("Лишний полив вреден корням")
            }
        } else {
            // Растение удалили на телефоне, пока карточка была открыта.
            Color.clear.onAppear { dismiss() }
        }
    }
}

/// Кольцо влажности: наливается водой, цвет — тень карточки.
private struct Dial<Label: View>: View {
    let moisture: Double
    let width: CGFloat
    let label: Label

    init(moisture: Double, width: CGFloat, @ViewBuilder label: () -> Label) {
        self.moisture = moisture
        self.width = width
        self.label = label()
    }

    var body: some View {
        let tint = WristTone.of(MoistureStatus(moisture: moisture))
        ZStack {
            Circle()
                .stroke(tint.opacity(0.22), lineWidth: width)
            Circle()
                .trim(from: 0, to: max(0.02, min(moisture, 1)))
                .stroke(tint, style: StrokeStyle(lineWidth: width,
                                                 lineCap: .round))
                .rotationEffect(.degrees(-90))
            label
        }
        .padding(width / 2)
    }
}

/// Часы всегда тёмные — берём тёмную половину таблицы приложения
/// (`Legible`), где проверяется контраст.
enum WristTone {
    static let water = inked(Legible.wet.dark)
    static let done = inked(Legible.ok.dark)

    /// Заливка кнопки «Полить» под белую надпись.
    static let fill = inked(Legible.accentFill.dark)

    /// Статус — из общего движка (`MoistureStatus`), цвета — тёмная
    /// половина таблицы `Legible`.
    static func of(_ status: MoistureStatus) -> Color {
        switch status.tone {
        case .warn: inked(Legible.soon.dark)
        case .alarm: inked(Legible.urgent.dark)
        case .water, .green, .secondary: water
        }
    }
}

/// Цвет из таблицы модели.
func inked(_ paint: Paint) -> Color {
    Color(red: paint.red / 255, green: paint.green / 255,
          blue: paint.blue / 255, opacity: paint.alpha)
}
