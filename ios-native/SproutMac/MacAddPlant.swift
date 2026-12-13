import SwiftUI

/// Каталог и ручной ввод работают с одним черновиком. Пока не нажали
/// «Добавить», ни новая комната, ни растение в синхронизацию не попадают.
struct MacAddPlant: View {
    @Environment(\.dismiss) private var dismiss
    private let garden = Garden.shared
    private let onAdded: (Plant.ID) -> Void
    private static let catalog = Herbarium.all

    @State private var query = ""
    @State private var species = ""
    @State private var nickname = ""
    @State private var room: String?
    @State private var newRoom: String
    @State private var days = 7.0
    @State private var last = Start.Last.today
    @State private var soil: Start.Soil?
    @FocusState private var searching: Bool

    init(room: String?, onAdded: @escaping (Plant.ID) -> Void) {
        let rooms = Garden.shared.rooms
        let current = rooms.first { $0.name == room } ?? rooms.first
        _room = State(initialValue: current?.name)
        _newRoom = State(initialValue: rooms.isEmpty ? macText("Дом", "Home") : "")
        self.onAdded = onAdded
    }

    private var kind: String {
        species.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var name: String {
        nickname.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var destination: String? {
        if let room {
            return garden.rooms.first { $0.name == room }?.name
        }
        let value = newRoom.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        // Как при добавлении комнаты на iPhone, регистр не различаем.
        return garden.rooms.first {
            $0.name.caseInsensitiveCompare(value) == .orderedSame
        }?.name ?? value
    }

    private var canAdd: Bool {
        (!kind.isEmpty || !name.isEmpty) && destination != nil
            && !garden.locked && !garden.damaged
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                catalogPane
                    .frame(width: 248)
                Divider()
                editor
            }
            Divider()
            HStack {
                Button(macText("Отмена", "Cancel")) { dismiss() }
                    .buttonStyle(.glass)
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(macText("Добавить", "Add"), action: add)
                    .buttonStyle(.glassProminent)
                    .keyboardShortcut(searching ? nil : .defaultAction)
                    .disabled(!canAdd)
            }
            .controlSize(.large)
            .padding(16)
        }
        .frame(width: 680, height: 484)
        .onChange(of: garden.rooms.map(\.name)) { _, names in
            // Комнату могли убрать на другом устройстве при открытом листе.
            if let room, !names.contains(room) {
                self.room = nil
                newRoom = ""
            }
        }
    }

    private var catalogPane: some View {
        let results = Herbarium.search(query, in: Self.catalog)
        let typed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: 12) {
            Text(macText("Каталог видов", "Species catalog"))
                .font(.headline)
            TextField(macText("Найти вид", "Search species"), text: $query)
                .textFieldStyle(.roundedBorder)
                .focused($searching)
                .onSubmit {
                    guard !typed.isEmpty else { return }
                    choose(results.first?.title ?? typed)
                }
            if results.isEmpty {
                Spacer()
                Text(macText("В каталоге такого вида нет", "No matching species"))
                    .foregroundStyle(.secondary)
                Button(macText("Использовать это название", "Use this name")) {
                    choose(typed)
                }
                Spacer()
            } else {
                List(results, selection: Binding<String?>(
                    get: { kind.isEmpty ? nil : kind },
                    set: { if let value = $0 { choose(value) } }
                )) { specimen in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(specimen.title)
                        if let interval = specimen.watering {
                            Text(Species.periodLabel(interval))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 3)
                    .tag(specimen.id)
                }
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.regularMaterial)
    }

    private var editor: some View {
        Form {
            Section(macText("Новое растение", "New plant")) {
                TextField(macText("Вид", "Species"), text: $species,
                          prompt: Text(macText("Из каталога или свой", "Choose or type a species")))
                TextField(macText("Имя", "Name"), text: $nickname,
                          prompt: Text(kind.isEmpty ? macText("Кличка", "Nickname") : kind))
                Picker(macText("Комната", "Room"), selection: $room) {
                    ForEach(garden.rooms) { place in
                        Text(place.name).tag(Optional(place.name))
                    }
                    Text(macText("Новая комната", "New room")).tag(String?.none)
                }
                if room == nil {
                    TextField(macText("Название комнаты", "Room name"), text: $newRoom)
                }
            }
            Section(macText("Полив", "Watering")) {
                Stepper(Species.periodLabel(days), value: $days,
                        in: 1...Double(Species.longest), step: 1)
                Picker(macText("Последний полив", "Last watered"), selection: $last) {
                    ForEach(Start.Last.allCases, id: \.self) { when in
                        Text(when.title).tag(when)
                    }
                }
                if last == .unknown {
                    Picker(macText("Земля", "Soil"), selection: $soil) {
                        Text(macText("Не проверял", "Not checked")).tag(Start.Soil?.none)
                        ForEach(Start.Soil.allCases, id: \.self) { state in
                            Text(state.title).tag(Optional(state))
                        }
                    }
                }
            }
            if let warning = Toxicity.of(kind), warning.harmful {
                Label(warning.line, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
        }
        .formStyle(.grouped)
    }

    private func choose(_ title: String) {
        species = title
        if let interval = Species.usual(for: title) {
            days = max(interval.rounded(), 1)
        }
    }

    private func add() {
        guard canAdd, let destination else { return }
        let speciesName = kind.isEmpty ? macText("Комнатное растение", "Houseplant") : kind
        let moisture = Start.moisture(last: last, soil: soil, period: days)
            ?? Start.unsure
        let plant = Plant.new(name: name.isEmpty ? speciesName : name,
                              species: speciesName, dryingDays: days, moisture: moisture)
        garden.add(plant, to: destination)
        onAdded(plant.id)
        dismiss()
    }
}
