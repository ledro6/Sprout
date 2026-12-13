import SwiftUI

/// Новая ступень награды: затемнение, медаль вырастает на месте, позади
/// неё вспыхивают искры, сверху сыплются блёстки её металла. Одна за раз;
/// следующая — после «Отлично».
struct Celebration: View {
    let rank: Rank
    let done: () -> Void

    @State private var shown = false

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.black.opacity(shown ? 0.62 : 0))
                .ignoresSafeArea()
            Glitter(alloy: rank.alloy)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            VStack(spacing: 14) {
                Text("Новая награда")
                    .font(Typography.groupTitle)
                    .foregroundStyle(.white.opacity(0.75))
                    .textCase(.uppercase)
                MedalStage(rank: rank, earned: true,
                           date: Cabinet.shared.date(rank))
                    .containerRelativeFrame(.vertical) { height, _ in
                        min(300, max(120, height * 0.4))
                    }
                    .environment(\.colorScheme, .dark)
                Text(rank.title)
                    .font(Typography.welcome)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                Text(Lang.format("%1$@ · уровень %2$lld из %3$lld",
                                 rank.alloy.title, rank.level,
                                 rank.award.levels))
                    .font(Typography.settingNote)
                    .foregroundStyle(.white.opacity(0.7))
                    .monospacedDigit()
                Text(rank.detail)
                    .font(Typography.settingRow)
                    .foregroundStyle(.white.opacity(0.78))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: finish) {
                    Text("Отлично")
                        .font(Typography.detail)
                        .frame(maxWidth: 220)
                }
                .buttonStyle(.glassProminent)
                .tint(Palette.accentFill)
                .controlSize(.large)
                .padding(.top, 10)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 28)
            .scaleEffect(shown ? 1 : 0.86)
            .opacity(shown ? 1 : 0)
            .modifier(CenteredOverlay())
        }
        .accessibilityAction(.escape) { finish() }
        .onAppear {
            withAnimation(.spring(duration: 0.6, bounce: 0.28)) { shown = true }
            Feel.done()
            Chime.save.play()
        }
    }

    private func finish() {
        guard shown else { return }
        withAnimation(Motion.leave) { shown = false }
        Task {
            try? await Task.sleep(for: .milliseconds(250))
            done()
        }
    }
}

/// Блёстки — квадратики металла медали и белые искры: падают, кружатся и
/// гаснут за три секунды. Холстом, по кадрам: сотня вью была бы дороже.
/// Ими же празднуется новый уровень садовника, см. `LevelUp`.
struct Glitter: View {
    let alloy: Alloy

    @State private var start = Date()

    @Environment(\.accessibilityReduceMotion) private var still

    private static let count = 90
    private static let seconds = 3.2

    var body: some View {
        if still {
            Color.clear
        } else {
            TimelineView(.animation) { frame in
                let elapsed = frame.date.timeIntervalSince(start)
                Canvas { context, size in
                    guard elapsed < Self.seconds else { return }
                    for index in 0 ..< Self.count {
                        draw(index, at: elapsed, in: size, into: &context)
                    }
                }
            }
        }
    }

    /// Всё о блёстке — из её номера: без случайных чисел кадр от кадра не
    /// мигал бы.
    private func draw(_ index: Int, at time: Double, in size: CGSize,
                      into context: inout GraphicsContext) {
        func unit(_ salt: Int) -> Double { Scatter.unit(index, salt) }
        let delay = unit(1) * 0.8
        let t = time - delay
        guard t > 0 else { return }
        let fall = 180 + unit(2) * 220
        let wobble = sin(t * (1.5 + unit(4) * 2)) * 18
        let x = CGFloat(unit(3) * Double(size.width) + wobble)
        let drop = -20 + t * fall + 60 * t * t
        guard drop < Double(size.height) + 20 else { return }
        let y = CGFloat(drop)
        let fade = max(0, 1 - t / (Self.seconds - delay))
        let spin = t * (3 + unit(5) * 5) + unit(6) * .pi
        let side = CGFloat(5 + unit(7) * 6)
        let sparkle = index % 4 == 0
        let tone = Channels.mix(alloy.dark, alloy.light, 0.4 + unit(8) * 0.6)
        let colour = sparkle ? Color.white
            : Color(red: tone.red / 255, green: tone.green / 255,
                    blue: tone.blue / 255)
        var piece = context
        piece.opacity = fade
        piece.translateBy(x: x, y: y)
        piece.rotate(by: .radians(spin))
        // Плоский квадратик, повёрнутый ребром, — сжат по одной оси.
        piece.scaleBy(x: 1, y: CGFloat(abs(cos(spin * 0.7)) * 0.8 + 0.2))
        let rect = CGRect(x: -side / 2, y: -side / 2, width: side,
                          height: sparkle ? side / 2 : side)
        piece.fill(Path(roundedRect: rect, cornerRadius: 1.2),
                   with: .color(colour))
    }
}

/// В компактном окне и с крупным шрифтом до последней кнопки можно
/// докрутить. Если всё помещается, содержимое остаётся в центре.
struct CenteredOverlay: ViewModifier {
    func body(content: Content) -> some View {
        ScrollView {
            content
                .frame(maxWidth: Metrics.readingWidth)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
    }
}
