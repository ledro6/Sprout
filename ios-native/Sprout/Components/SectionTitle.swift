import SwiftUI

/// Заголовок раздела. Не системный: системный при прокрутке переезжает в
/// панель сверху, а этот уезжает с содержимым, как в Музыке.
struct SectionTitle: View {
    let text: LocalizedStringKey

    init(_ text: LocalizedStringKey) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.largeTitle.bold())
            .foregroundStyle(Palette.ink)
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Metrics.contentMargin)
            .padding(.top, 4)
            .padding(.bottom, 6)
            .sproutRide()
    }
}
