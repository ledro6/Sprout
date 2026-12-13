import SwiftUI

/// Поиск. Поле — системное: `searchable` висит внутри стека навигации, иначе
/// система ставит поле по-старому, сверху, а не внизу у панели.
struct SearchView: View {
    @Environment(Garden.self) private var garden
    @Environment(\.verticalSizeClass) private var heightClass

    @State private var query = ""

    private let recents = Recents.shared

    @Namespace private var cardZoom

    @State private var path: [Plant.ID] = []
    @State private var opening: Plant.ID?

    /// Ничего не нашлось — запрос можно задать саду вопросом.
    @State private var asking = false

    private var asked: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var results: [Plant] {
        Settings.shared.order.arrange(garden.search(query))
    }

    /// Вид из каталога, похожий на запрос, — строкой под растениями.
    /// Больше трёх — уже не ответ, а список: он в «Добавить».
    private var kinds: [Specimen] {
        asked.isEmpty ? [] : Array(Herbarium.search(asked).prefix(3))
    }

    /// Открытая страница вида.
    @State private var specimen: Specimen?

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SproutHead("Поиск")
                    Group {
                        if asked.isEmpty {
                            history
                                .frame(maxWidth: Metrics.readingWidth)
                        } else {
                            let plants = results
                            let matches = kinds
                            if plants.isEmpty && matches.isEmpty {
                                nothing
                                    .frame(maxWidth: Metrics.readingWidth)
                            } else {
                                if !plants.isEmpty { grid(plants) }
                                if !matches.isEmpty {
                                    catalog(matches, first: plants.isEmpty)
                                        .frame(maxWidth: Metrics.readingWidth)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .hintSpot(.searchBoard)
                }
            }
            // Вход во вкладку — плавно; фон стоит.
            .modifier(TabEntrance())
            .background { SproutBackground() }
            .sproutSoftTop()
            .walk(.search)
            .navigationDestination(for: Plant.ID.self) { id in
                PlantView(plantID: id)
                    .navigationTransition(.zoom(sourceID: id, in: cardZoom))
            }
            // Строкой над панелью вкладок, а не свёрнутой лупой сверху: на
            // вкладке поиска поле и есть весь экран.
            .searchable(text: $query, prompt: "Найти растение")
            // Подстановку запроса делает `searchCompletion`.
            .searchSuggestions {
                ForEach(recents.queries, id: \.self) { past in
                    Label(past, systemImage: "clock.arrow.circlepath")
                        .searchCompletion(past)
                }
            }
            .onSubmit(of: .search) { recents.remember(asked) }
        }
        .sheet(isPresented: $asking) {
            AskView(draft: asked).environment(garden)
        }
        .sheet(item: $specimen) { chosen in
            NavigationStack {
                SpecimenView(specimen: chosen) {
                    specimen = nil
                    Sowing.shared.ask(chosen)
                }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Закрыть", role: .close) { specimen = nil }
                    }
                }
            }
        }
        // Ореол вернувшейся карточки — с выдержкой, как на главной.
        .task(id: path.isEmpty) {
            guard path.isEmpty, opening != nil else { return }
            await Motion.haloBack { opening = nil }
        }
    }

    /// Прежние запросы — и плашкой на самом экране: подсказка под полем
    /// видна, только пока оно раскрыто.
    @ViewBuilder
    private var history: some View {
        if recents.queries.isEmpty {
            hint(Lang.text("Найдётся по кличке или по виду — «Баксик», «Монстера»."),
                 icon: "magnifyingglass")
        } else {
            VStack(alignment: .leading, spacing: 14) {
                SproutGroup("Недавно искали") {
                    ForEach(Array(recents.queries.enumerated()),
                            id: \.element) { item in
                        if item.offset > 0 { SproutDivider() }
                        Button { again(item.element) } label: {
                            SproutLink(item.element,
                                       icon: "clock.arrow.circlepath")
                        }
                        .buttonStyle(.plain)
                        .transition(.blurReplace)
                        .contextMenu {
                            Button(role: .destructive) {
                                withAnimation(Motion.pill) {
                                    recents.forget(item.element)
                                }
                            } label: {
                                Label("Забыть", systemImage: "xmark")
                            }
                        }
                    }
                }
                .sproutRide()
                .hintSpot(.searchRecents)

                Button("Очистить", role: .destructive) {
                    withAnimation(Motion.pill) { recents.clear() }
                }
                .buttonStyle(.glass)
                .font(Typography.settingNote)
            }
            .padding(.horizontal, Metrics.contentMargin)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
    }

    /// Под пустым поиском — «Спросить сад» с набранным: может, это и не
    /// кличка, а вопрос. Телефон без Apple Intelligence вовсе —
    /// кнопки нет (`Muse.offered`); выключена или грузится — лист объяснит.
    private var nothing: some View {
        VStack(spacing: 18) {
            hint(Lang.format("По запросу «%@» ничего не найдено", asked),
                 icon: "leaf")
            if Muse.shown(.ask) {
                Button { asking = true } label: {
                    Label("Спросить сад",
                          systemImage: "bubble.left.and.text.bubble.right")
                }
                .buttonStyle(.glass)
                .font(Typography.settingNote)
            }
        }
    }

    private func hint(_ text: String, icon: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 30, weight: .regular))
                .foregroundStyle(.tertiary)
            Text(text)
                .font(Typography.settingNote)
                .foregroundStyle(Palette.secondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 48)
        .padding(.top, heightClass == .compact ? 24 : 140)
    }

    private func grid(_ results: [Plant]) -> some View {
        Shelf(Settings.shared.look) {
            ForEach(results) { plant in
                PlantTile(plant: plant, look: Settings.shared.look,
                          opening: opening, zoom: cardZoom, open: show)
                    .id(plant.id)
            }
        }
        .padding(.horizontal, Metrics.contentMargin)
        .padding(.top, 14)
        .padding(.bottom, 28)
    }

    /// Виды из каталога: в саду такого может и не быть, а посадить —
    /// можно.
    private func catalog(_ kinds: [Specimen], first: Bool) -> some View {
        SproutGroup("Каталог видов") {
            ForEach(Array(kinds.enumerated()), id: \.element.id) { item in
                if item.offset > 0 { SproutDivider() }
                Button {
                    recents.remember(asked)
                    specimen = item.element
                } label: {
                    SpecimenRow(specimen: item.element)
                }
                .buttonStyle(.plain)
            }
        }
        .sproutRide()
        .padding(.horizontal, Metrics.contentMargin)
        .padding(.top, first ? 14 : 0)
        .padding(.bottom, 28)
    }

    private func again(_ past: String) {
        query = past
        recents.remember(past)
    }

    /// Гашение ореола и переход — разными проходами, см. главную. Нашли и
    /// открыли — запрос был нужен.
    private func show(_ id: Plant.ID) {
        recents.remember(asked)
        opening = id
        Task { @MainActor in path.append(id) }
    }
}
