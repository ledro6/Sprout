import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

struct MacPlantDetail: View {
    let plant: Plant

    var body: some View {
        if let current = Garden.shared.plant(id: plant.id) {
            // Смена выбора сбрасывает отмену полива и открытые диалоги.
            MacPlantInspector(plant: current)
                .id(current.id)
        }
    }
}

private struct MacPlantInspector: View {
    let plant: Plant
    private let garden = Garden.shared
    @State private var editing: Plant?
    @State private var confirmWater = false
    @State private var undo: Pour?
    @State private var showAll = false

    private var recent: Watering? {
        Kinship.shared.recent(plant.id, in: garden.log)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                water
                care
                MacPlantJournal(plant: plant)
                wateringLog
            }
            .padding(22)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .sheet(item: $editing) { MacPlantEditor(original: $0) }
        .alert(macText("Полить ещё раз?", "Water again?"), isPresented: $confirmWater) {
            Button(macText("Всё равно полить", "Water anyway")) {
                undo = garden.water(plant.id, anyway: true)
            }
            Button(macText("Отмена", "Cancel"), role: .cancel) {}
        } message: {
            if let recent {
                Text(Family.again(recent))
            } else {
                Text(macText("Земля ещё влажная. ", "The soil is still moist. ") + plant.moistureLine)
            }
        }
        .task(id: undo?.when) {
            guard undo != nil else { return }
            try? await Task.sleep(for: .seconds(12))
            if !Task.isCancelled { undo = nil }
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            MacPlantPhoto(plant: plant, size: 78)
            VStack(alignment: .leading, spacing: 5) {
                Text(plant.name).font(.title.bold()).textSelection(.enabled)
                Text(plant.species).foregroundStyle(.secondary)
                if let room = garden.roomName(of: plant.id) {
                    Label(room, systemImage: "house").font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { editing = plant } label: {
                Label(macText("Изменить растение", "Edit plant"), systemImage: "pencil")
                    .labelStyle(.iconOnly)
            }
            .help(macText("Изменить растение", "Edit plant"))
            .buttonStyle(.glass)
        }
    }

    private var water: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                Label(plant.nextWateringText, systemImage: "drop.fill")
                    .font(.headline)
                ProgressView(value: min(max(plant.moisture, 0), 1))
                    .tint(plant.needsWaterToday ? .orange : .blue)
                    .accessibilityLabel(macText("Влажность", "Moisture"))
                Text(plant.moistureLine).font(.callout).foregroundStyle(.secondary)
                if plant.isSnoozed(), let until = plant.snoozed {
                    Text(macText("Отложено до ", "Snoozed until ") +
                         until.formatted(date: .abbreviated, time: .shortened))
                        .font(.callout)
                }
                HStack {
                    if let pour = undo {
                        Label(macText("Полито", "Watered"), systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Button(macText("Отменить", "Undo")) {
                            garden.unwater(pour)
                            undo = nil
                        }
                        .buttonStyle(.glass)
                    } else {
                        Button {
                            if garden.wetCheck(plant.id) != nil || recent != nil {
                                confirmWater = true
                            } else {
                                undo = garden.water(plant.id)
                            }
                        } label: {
                            Label(macText("Полить", "Water"), systemImage: "drop")
                        }
                        .buttonStyle(.glassProminent)
                        .tint(.blue)
                        if plant.needsWaterToday {
                            Button(macText("На завтра", "Snooze a day")) {
                                garden.snooze(plant.id)
                            }
                            .buttonStyle(.glass)
                        }
                    }
                }
                .controlSize(.large)
            }
            .padding(8)
        }
    }

    @ViewBuilder private var care: some View {
        let plan = plant.tending
        if plan.feedEvery != nil || plan.repotEvery != nil || !plan.errands.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text(macText("Уход", "Care")).font(.headline)
                if let feed = plan.feedLabel {
                    careRow(feed, icon: "leaf", due: plan.feedDue, elapsed: plan.sinceFed) {
                        garden.feed(plant.id)
                    }
                }
                if let repot = plan.repotLabel {
                    careRow(repot, icon: "tree", due: plan.repotDue, elapsed: plan.sinceRepot) {
                        garden.repot(plant.id)
                    }
                }
                ForEach(plan.errands) { duty in
                    if let label = plan.label(duty) {
                        careRow(label, icon: duty.icon, due: plan.due(duty),
                                elapsed: plan.since(duty)) {
                            garden.did(duty, on: plant.id)
                        }
                    }
                }
            }
        }
    }

    private func careRow(_ title: String, icon: String, due: Bool, elapsed: Double,
                         action: @escaping () -> Void) -> some View {
        HStack {
            Image(systemName: icon)
                .frame(width: 20)
                .foregroundStyle(due ? Color.orange : Color.secondary)
                .accessibilityHidden(true)
            Text(title)
            Spacer()
            Button(macText("Готово", "Done"), action: action)
                .accessibilityLabel(macText("Готово — ", "Done — ") + title)
                .disabled(elapsed < 1.0 / 1440)
        }
    }

    private var wateringLog: some View {
        let entries = garden.log.reversed().filter { $0.plant == plant.id }
        return LazyVStack(alignment: .leading, spacing: 10) {
            Divider()
            Text(macText("История поливов", "Watering history")).font(.headline)
            if entries.isEmpty {
                Text(macText("Поливов пока нет", "No waterings yet")).foregroundStyle(.secondary)
            }
            ForEach(entries.prefix(showAll ? entries.count : 5), id: \.when) { entry in
                HStack {
                    Image(systemName: "drop.fill").foregroundStyle(.blue)
                    VStack(alignment: .leading) {
                        Text(entry.when.formatted(date: .abbreviated, time: .shortened))
                        if let author = Kinship.shared.signature(entry) {
                            Text(author).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if Kinship.shared.waiting(entry) {
                        Image(systemName: "icloud.and.arrow.up")
                            .accessibilityLabel(macText("Ожидает отправки", "Pending upload"))
                    }
                    if let left = entry.left {
                        Text(left, format: .percent.precision(.fractionLength(0)))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .help(macText("Влажность до полива", "Moisture before watering"))
                    }
                }
            }
            if entries.count > 5 {
                Button(showAll ? macText("Свернуть", "Show less") : macText("Все поливы", "Show all")) {
                    showAll.toggle()
                }
                .buttonStyle(.link)
            }
        }
    }
}

private struct MacPlantEditor: View {
    let original: Plant
    private let garden = Garden.shared
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var species: String
    @State private var days: Double
    @State private var room: String
    @State private var feed: Double
    @State private var repot: Double
    @State private var duties: [Duty: Double]
    @State private var conflict = false
    private let originalRoom: String

    init(original: Plant) {
        self.original = original
        originalRoom = Garden.shared.roomName(of: original.id) ?? ""
        _room = State(initialValue: originalRoom)
        _name = State(initialValue: original.name)
        _species = State(initialValue: original.species)
        _days = State(initialValue: original.dryingDays)
        _feed = State(initialValue: original.tending.feedEvery ?? 0)
        _repot = State(initialValue: original.tending.repotEvery ?? 0)
        _duties = State(initialValue: original.tending.duties ?? [:])
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section(macText("Растение", "Plant")) {
                    TextField(macText("Имя", "Name"), text: $name)
                    TextField(macText("Вид", "Species"), text: $species)
                    Picker(macText("Комната", "Room"), selection: $room) {
                        ForEach(garden.rooms) { Text($0.name).tag($0.name) }
                    }
                    Stepper(value: $days, in: 1...Double(Species.longest), step: 1) {
                        LabeledContent(macText("Высыхание", "Drying time"),
                                       value: Species.periodLabel(days))
                    }
                }
                Section(macText("График ухода", "Care schedule")) {
                    interval(macText("Подкормка", "Feeding"), value: $feed,
                             choices: [7, 14, 21, 30, 45, 60])
                    interval(macText("Пересадка", "Repotting"), value: $repot,
                             choices: Care.repotMonths.map { Care.days(months: $0) })
                    ForEach(Duty.allCases) { duty in
                        interval(duty.title, value: Binding(
                            get: { duties[duty] ?? 0 },
                            set: { duties[duty] = $0 }
                        ), choices: duty.choices.map { Double($0) })
                    }
                }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button(macText("Отмена", "Cancel")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(macText("Сохранить", "Save"), action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                              species.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                              !garden.rooms.contains { $0.name == room })
            }
            .padding()
        }
        .frame(width: 410, height: 510)
        .alert(macText("Карточка изменилась", "Plant details changed"), isPresented: $conflict) {
            Button(macText("Закрыть", "Close")) { dismiss() }
        } message: {
            Text(macText("Откройте настройки растения заново, чтобы увидеть последние изменения.",
                         "Reopen the plant editor to see the latest changes."))
        }
    }

    private func interval(_ title: String, value: Binding<Double>, choices: [Double]) -> some View {
        let options = Set(choices + [value.wrappedValue]).filter { $0 > 0 }.sorted()
        return Picker(title, selection: value) {
            Text(macText("Выключено", "Off")).tag(0.0)
            ForEach(options, id: \.self) { days in
                Text(Species.periodLabel(days)).tag(days)
            }
        }
    }

    private func save() {
        // Не затереть изменения другого устройства, пока редактор открыт.
        guard let current = garden.plant(id: original.id),
              current.name == original.name, current.species == original.species,
              current.dryingDays == original.dryingDays,
              current.tending.feedEvery == original.tending.feedEvery,
              current.tending.repotEvery == original.tending.repotEvery,
              current.tending.duties == original.tending.duties,
              garden.roomName(of: original.id) == originalRoom else {
            conflict = true
            return
        }
        if name != original.name || species != original.species || days != original.dryingDays {
            garden.tune(original.id, name: name, species: species, dryingDays: days)
        }
        let schedule: [Duty: Double?] = duties.mapValues { $0 > 0 ? $0 : nil }
        garden.tend(original.id, feedEvery: feed > 0 ? feed : nil,
                    repotEvery: repot > 0 ? repot : nil, duties: schedule)
        if room != originalRoom { garden.relocate(original.id, to: room) }
        dismiss()
    }
}

private struct MacPlantJournal: View {
    let plant: Plant
    @State private var writing = false
    @State private var note = ""
    @State private var importing = false
    @State private var saving = false
    @State private var failed = false
    @State private var preview: Snap?
    @State private var moreNotes = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
            HStack {
                Text(macText("Дневник", "Journal")).font(.headline)
                Spacer()
                if saving { ProgressView().controlSize(.small) }
                Button { importing = true } label: {
                    Label(macText("Добавить фото", "Add photo"), systemImage: "photo.badge.plus")
                        .labelStyle(.iconOnly)
                }
                .disabled(saving)
                .help(macText("Добавить фото", "Add photo"))
                Button { writing = true } label: {
                    Label(macText("Заметка", "Note"), systemImage: "square.and.pencil")
                }
            }
            .buttonStyle(.glass)
            if !plant.snaps.isEmpty {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 10) {
                        ForEach(plant.snaps.reversed(), id: \.file) { snap in
                            Button { preview = snap } label: {
                                VStack {
                                    MacJournalImage(file: snap.file, pixels: 220)
                                        .frame(width: 92, height: 92)
                                        .clipShape(.rect(cornerRadius: 12))
                                    Text(snap.date.formatted(date: .numeric, time: .omitted))
                                        .font(.caption)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.bottom, 6)
                }
            }
            notes
        }
        .sheet(isPresented: $writing) {
            VStack(alignment: .leading, spacing: 14) {
                Text(macText("Новая заметка", "New note")).font(.headline)
                TextEditor(text: $note)
                    .accessibilityLabel(macText("Текст заметки", "Note text"))
                    .frame(height: 110)
                    .clipShape(.rect(cornerRadius: 8))
                HStack {
                    Spacer()
                    Button(macText("Отмена", "Cancel")) { writing = false }
                        .keyboardShortcut(.cancelAction)
                    Button(macText("Добавить", "Add")) {
                        Garden.shared.addJot(plant.id, text: note)
                        note = ""
                        writing = false
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(20)
            .frame(width: 360)
        }
        .sheet(isPresented: Binding(get: { preview != nil }, set: { if !$0 { preview = nil } })) {
            if let preview { MacPhotoPreview(snap: preview, plantID: plant.id) }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image]) { result in
            Task { @MainActor in
                switch result {
                case .success(let url): savePhoto(url)
                case .failure: failed = true
                }
            }
        }
        .alert(macText("Не удалось добавить фото", "Couldn’t add photo"),
               isPresented: $failed) {
            Button(macText("Закрыть", "Close")) {}
        } message: {
            Text(macText("Проверьте файл и свободное место на диске.",
                         "Check the image file and available disk space."))
        }
    }

    private var notes: some View {
        let items = plant.journal
        return VStack(alignment: .leading, spacing: 10) {
            if items.isEmpty && plant.snaps.isEmpty {
                Text(macText("Добавьте фото или запишите наблюдение.",
                             "Add a photo or jot down an observation."))
                    .foregroundStyle(.secondary)
            }
            ForEach(items.reversed().prefix(moreNotes ? items.count : 3), id: \.self) { jot in
                MacJournalNote(plant: plant, jot: jot)
            }
            if items.count > 3 {
                Button(moreNotes ? macText("Свернуть", "Show less") : macText("Все заметки", "All notes")) {
                    moreNotes.toggle()
                }
                .buttonStyle(.link)
            }
        }
    }

    private func savePhoto(_ url: URL) {
        let id = plant.id
        saving = true
        Task {
            let file = await Task.detached(priority: .userInitiated) {
                MacPhotoIO.importPhoto(url)
            }.value
            saving = false
            if let file {
                Garden.shared.addSnap(id, file: file)
            } else {
                failed = true
            }
        }
    }
}

private struct MacJournalNote: View {
    let plant: Plant
    let jot: Jot
    @State private var deleting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(jot.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button { deleting = true } label: {
                    Label(macText("Удалить заметку", "Delete note"), systemImage: "trash")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
            }
            Text(jot.text).textSelection(.enabled)
        }
        .alert(macText("Удалить заметку?", "Delete note?"), isPresented: $deleting) {
            Button(macText("Удалить", "Delete"), role: .destructive) {
                if jot == plant.legacyJot {
                    Garden.shared.note(plant.id, "")
                } else {
                    Garden.shared.removeJot(plant.id, jot)
                }
            }
            Button(macText("Отмена", "Cancel"), role: .cancel) {}
        }
    }
}

private struct MacPhotoPreview: View {
    let snap: Snap
    let plantID: Plant.ID
    @Environment(\.dismiss) private var dismiss
    @State private var deleting = false

    var body: some View {
        VStack {
            MacJournalImage(file: snap.file, pixels: 1600, fit: true)
                .frame(width: 460, height: 360)
            HStack {
                Text(snap.date.formatted(date: .abbreviated, time: .shortened))
                Spacer()
                Button(macText("Удалить", "Delete"), role: .destructive) { deleting = true }
                Button(macText("Закрыть", "Close")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding()
        .alert(macText("Удалить фото из дневника?", "Delete journal photo?"), isPresented: $deleting) {
            Button(macText("Удалить", "Delete"), role: .destructive) {
                Garden.shared.removeSnap(plantID, file: snap.file)
                dismiss()
            }
            Button(macText("Отмена", "Cancel"), role: .cancel) {}
        }
    }
}

struct MacPlantPhoto: View {
    let plant: Plant
    let size: CGFloat

    var body: some View {
        ZStack {
            Color.green.opacity(0.09)
            if let cover = plant.cover {
                MacJournalImage(file: cover, pixels: Int(size * 2))
                    .id(cover)
            } else {
                Image(plant.photo)
                    .resizable()
                    .scaledToFit()
                    .padding(size * 0.06)
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: size * 0.25))
        .accessibilityHidden(true)
    }
}

private struct MacJournalImage: View {
    let file: String
    let pixels: Int
    var fit = false
    @State private var thumbnail: CGImage?

    var body: some View {
        ZStack {
            if let thumbnail {
                Image(decorative: thumbnail, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: fit ? .fit : .fill)
            } else {
                Image(systemName: "photo").foregroundStyle(.secondary)
            }
        }
        .task(id: Kinship.shared.photoRevision) {
            // В iCloud запись о растении иногда приходит раньше её снимка.
            guard thumbnail == nil, Family.safe(file: file), let url = Shots.url(file) else { return }
            let limit = pixels
            let image = await Task.detached(priority: .utility) {
                MacPhotoIO.thumbnail(url, pixels: limit)
            }.value
            if !Task.isCancelled { thumbnail = image }
        }
    }
}

private enum MacPhotoIO {
    nonisolated static func thumbnail(_ url: URL, pixels: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: pixels,
            kCGImageSourceShouldCacheImmediately: true
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// В iCloud идёт новый JPEG без координат и других метаданных исходника.
    nonisolated static func importPhoto(_ url: URL) -> String? {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let data = NSMutableData()
        guard let image = thumbnail(url, pixels: 1920),
              let destination = CGImageDestinationCreateWithData(
                data as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        let options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.84]
        CGImageDestinationAddImage(destination, image, options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return Shots.keep(data as Data)
    }
}
