import SwiftUI

private enum MacShelf: Hashable {
    case all, today, archive, room(String)

    var title: String {
        switch self {
        case .all: macText("Все растения", "All plants")
        case .today: macText("Полить сегодня", "Water today")
        case .archive: macText("Архив", "Archive")
        case .room(let name): name
        }
    }

    var room: String? {
        if case .room(let name) = self { return name }
        return nil
    }
}

struct MacGardenWindow: View {
    private let garden = Garden.shared
    private let cloud = Kinship.shared
    @State private var shelf: MacShelf? = .all
    @State private var selection: Plant.ID?
    @State private var query = ""
    @State private var adding = false
    @State private var editingRoom = false
    @State private var oldName: String?
    @State private var newName = ""
    @State private var confirmRemoval: Plant?
    @State private var restoreFailed = false

    private var current: MacShelf { shelf ?? .all }

    private var visible: [Plant] {
        let plants: [Plant]
        switch current {
        case .all: plants = garden.rooms.flatMap(\.plants)
        case .today: plants = MoistureStatus.needsWater(in: garden.rooms)
        case .archive: plants = garden.archive.map(\.plant)
        case .room(let name): plants = garden.rooms.first { $0.name == name }?.plants ?? []
        }
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return plants }
        return Seed.search(text, in: [Room(name: "", plants: plants)])
    }

    var body: some View {
        if garden.damaged || garden.locked {
            recovery
        } else {
            workspace
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if garden.saveFailed {
                        HStack {
                            Label(macText("Сад не сохранён. Проверьте свободное место.",
                                          "Garden not saved. Check free disk space."),
                                  systemImage: "exclamationmark.triangle")
                            Spacer()
                            Button(macText("Повторить", "Retry")) {
                                garden.save()
                                if !garden.saveFailed { cloud.wake() }
                            }
                        }
                        .padding().background(.regularMaterial)
                    }
                }
        }
    }

    private var workspace: some View {
        let plants = visible
        return NavigationSplitView {
            sidebar.navigationSplitViewColumnWidth(min: 168, ideal: 205, max: 300)
        } content: {
            plantList(plants)
                .navigationTitle(current.title)
                .navigationSplitViewColumnWidth(min: 218, ideal: 280, max: 430)
        } detail: {
            detail(plants.first { $0.id == selection })
                .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)
                .toolbar { tools }
        }
        .onChange(of: plants.map(\.id), initial: true) { _, ids in
            if !ids.contains(where: { $0 == selection }) { selection = ids.first }
        }
        .onChange(of: garden.rooms.map(\.name)) { _, names in
            if let room = current.room, !names.contains(room) { shelf = .all }
        }
        .sheet(isPresented: $adding) {
            MacAddPlant(room: current.room) { id in
                query = ""
                shelf = garden.roomName(of: id).map(MacShelf.room) ?? .all
                selection = id
            }
        }
        .alert(oldName == nil ? macText("Новая комната", "New room") : macText("Переименовать", "Rename room"),
               isPresented: $editingRoom) {
            TextField(macText("Название", "Room name"), text: $newName)
            Button(macText("Сохранить", "Save"), action: storeRoom)
                .disabled(!validRoom)
            Button(macText("Отмена", "Cancel"), role: .cancel) {}
        }
        .alert(macText("Удалить растение?", "Delete plant?"),
               isPresented: Binding(get: { confirmRemoval != nil }, set: { if !$0 { confirmRemoval = nil } }),
               presenting: confirmRemoval) { plant in
            Button(macText("Удалить", "Delete"), role: .destructive) {
                guard let gone = garden.remove(plant.id) else { return }
                garden.purge(plant.id)
                let kept = Family.photos(garden.whole)
                if !garden.saveFailed {
                    for file in gone.plant.files where Family.safe(file: file) && !kept.contains(file) {
                        Shots.drop(file)
                    }
                }
            }
            Button(macText("Отмена", "Cancel"), role: .cancel) {}
        } message: { plant in
            Text(plant.name + macText(" и история поливов будут удалены на всех синхронизированных устройствах.",
                                      " and its watering history will be deleted from all synced devices."))
        }
    }

    private var sidebar: some View {
        List(selection: $shelf) {
            Section(macText("Мой сад", "My garden")) {
                Label(MacShelf.all.title, systemImage: "leaf").tag(MacShelf.all)
                    .badge(garden.plantCount)
                Label(MacShelf.today.title, systemImage: "drop").tag(MacShelf.today)
                    .badge(MoistureStatus.needsWater(in: garden.rooms).count)
                Label(MacShelf.archive.title, systemImage: "archivebox").tag(MacShelf.archive)
                    .badge(garden.archive.count)
            }
            Section {
                ForEach(garden.rooms) { room in
                    Label(room.name, systemImage: room.atDacha ? "sun.max" : "house")
                        .tag(MacShelf.room(room.name)).badge(room.plants.count)
                        .contextMenu {
                            Button(macText("Переименовать…", "Rename…")) { editRoom(room.name) }
                            if room.plants.isEmpty {
                                Button(macText("Удалить пустую комнату", "Delete empty room"), role: .destructive) {
                                    guard garden.rooms.first(where: { $0.name == room.name })?.plants.isEmpty == true else { return }
                                    garden.deleteRoom(room.name)
                                }
                            }
                        }
                }
            } header: {
                HStack {
                    Text(macText("Комнаты", "Rooms"))
                    Spacer()
                    Button { editRoom(nil) } label: {
                        Label(macText("Новая комната", "New room"), systemImage: "plus.circle")
                            .labelStyle(.iconOnly)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            SettingsLink { MacCloudStatus().lineLimit(3).frame(maxWidth: .infinity, alignment: .leading) }
                .buttonStyle(.plain).padding(14)
                .help(macText("Синхронизация и перенос сада", "Sync and transfer garden"))
        }
    }

    private func plantList(_ plants: [Plant]) -> some View {
        List(plants, selection: $selection) { plant in
            HStack(spacing: 10) {
                MacPlantPhoto(plant: plant, size: 42)
                VStack(alignment: .leading, spacing: 4) {
                    Text(plant.name).font(.headline)
                    Text(current == .archive ? plant.species : plant.nextWateringText)
                        .font(.caption).foregroundStyle(.secondary)
                }
                .lineLimit(2)
                Spacer(minLength: 0)
                if plant.needsWaterToday && current != .archive {
                    Image(systemName: "drop.fill").foregroundStyle(.orange).accessibilityHidden(true)
                }
            }
            .padding(.vertical, 5)
            .tag(plant.id)
            .contextMenu { actions(plant) }
        }
        .listStyle(.inset)
        .searchable(text: $query, prompt: Text(macText("Название, вид, заметка", "Name, species, note")))
        .overlay {
            if plants.isEmpty {
                Text(query.isEmpty ? macText("Нет растений", "No plants") : macText("Ничего не найдено", "No results"))
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private func actions(_ plant: Plant) -> some View {
        if current == .archive {
            Button(macText("Вернуть из архива", "Restore from archive")) { restore(plant) }
        } else {
            Button(macText("В архив", "Archive")) { garden.retire(plant.id) }
            Button(macText("Удалить…", "Delete…"), role: .destructive) { confirmRemoval = plant }
        }
    }

    @ToolbarContentBuilder private var tools: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            if Kinship.enabled && cloud.mode != .off {
                Button {
                    Task { await cloud.syncNow() }
                } label: {
                    Label(macText("Синхронизировать", "Sync"), systemImage: "arrow.triangle.2.circlepath.icloud")
                }
                .keyboardShortcut("r")
                .disabled(cloud.busy)
            }
            if let selection, let plant = visible.first(where: { $0.id == selection }) {
                Menu { actions(plant) } label: {
                    Label(macText("Действия", "Actions"), systemImage: "ellipsis.circle")
                }
            }
            Button { adding = true } label: {
                Label(macText("Добавить растение", "Add plant"), systemImage: "plus")
            }
            .keyboardShortcut("n")
        }
    }

    @ViewBuilder private func detail(_ plant: Plant?) -> some View {
        if let plant {
            if current == .archive {
                VStack(spacing: 12) {
                    MacPlantPhoto(plant: plant, size: 120)
                    Text(plant.name).font(.title2.bold())
                    Text(plant.species).foregroundStyle(.secondary)
                    Button(macText("Вернуть из архива", "Restore from archive")) { restore(plant) }
                        .buttonStyle(.glassProminent)
                }
            } else {
                MacPlantDetail(plant: plant)
            }
        } else if !query.isEmpty {
            ContentUnavailableView.search(text: query)
        } else if current == .today {
            ContentUnavailableView(macText("Сегодня поливать не нужно", "No watering due today"), systemImage: "drop")
        } else if current == .archive {
            ContentUnavailableView(macText("Архив пуст", "Archive is empty"), systemImage: "archivebox")
        } else {
            VStack(spacing: 15) {
                Image(systemName: "leaf.fill").font(.system(size: 58)).foregroundStyle(.green.gradient)
                Text(macText("Ваш сад на Mac", "Your garden on Mac")).font(.largeTitle.bold())
                Button(macText("Добавить растение", "Add plant")) { adding = true }
                    .buttonStyle(.glassProminent).controlSize(.large).tint(.green)
                SettingsLink {
                    Text(Kinship.enabled ? macText("Подключить сад из iCloud", "Connect an iCloud garden")
                         : macText("Загрузить копию с iPhone", "Import a copy from iPhone"))
                }
                .buttonStyle(.link)
            }
            .padding()
        }
    }

    private var recovery: some View {
        VStack(spacing: 16) {
            Label(macText("Не удалось открыть сад", "Cannot open the garden"), systemImage: "externaldrive.badge.exclamationmark")
                .font(.title2)
            if garden.locked {
                Button(macText("Повторить", "Retry")) { garden.unlock(); cloud.wake() }
            } else {
                Button(macText("Восстановить из копии", "Restore from backup")) {
                    restoreFailed = !garden.restoreCopy()
                    if !restoreFailed { cloud.wake() }
                }
                if restoreFailed {
                    Text(macText("Нет читаемой копии. Повреждённый файл сохранён отдельно.",
                                 "No readable backup. The damaged file was kept separately."))
                    Button(macText("Начать заново", "Start over")) {
                        cloud.wake()
                        if cloud.mode == .off { garden.startOver() }
                        else { garden.dismissDamage(); cloud.wake() }
                    }
                }
            }
        }
    }

    private var validRoom: Bool {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        return !name.isEmpty && !garden.rooms.contains {
            $0.name != oldName && $0.name.caseInsensitiveCompare(name) == .orderedSame
        }
    }

    private func editRoom(_ name: String?) {
        oldName = name
        newName = name ?? ""
        editingRoom = true
    }

    private func storeRoom() {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        let saved = oldName.map { garden.renameRoom($0, to: name) } ?? garden.addRoom(name)
        if saved { shelf = .room(name) }
    }

    private func restore(_ plant: Plant) {
        garden.revive(plant.id)
        shelf = .all
        selection = plant.id
    }
}
