import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

private func transferText(_ ru: String, _ en: String) -> String {
    Bundle.main.preferredLocalizations.first?.hasPrefix("ru") == true ? ru : en
}

/// Разовый перенос между установками. Файлы можно сохранить в iCloud Drive
/// даже с Personal Team. Синхронизацией после переноса занимается Kinship.
struct GardenTransfer: View {
    private var garden: Garden { .shared }
    private var kin: Kinship { .shared }
    @State private var document: GardenCopyFile?
    @State private var exporting = false
    @State private var importing = false
    @State private var working = false
    @State private var message: String?

    private var empty: Bool {
        garden.rooms.isEmpty && garden.log.isEmpty && garden.archive.isEmpty
            && garden.skips.isEmpty
    }

    private var ready: Bool {
        !garden.locked && !garden.damaged && !garden.saveFailed && !kin.busy
    }

    private var canRestore: Bool { ready && empty && kin.mode == .off }
    private var canExport: Bool { ready && !empty && kin.mode != .guest }

    var body: some View {
        let title = transferText("Перенос сада", "Transfer garden")
        Group {
            #if os(iOS)
            SproutGroup(LocalizedStringKey(title)) {
                controls
                    .font(Typography.settingRow)
                hint
                    .font(Typography.settingNote)
                    .foregroundStyle(Palette.secondaryText)
            }
            #else
            Section {
                controls
            } header: {
                Text(title)
            } footer: {
                hint
            }
            #endif
        }
        .fileExporter(isPresented: $exporting, document: document,
                      contentType: .json, defaultFilename: "Sprout-Garden") { result in
            document = nil
            switch result {
            case .success:
                message = transferText("Копия сохранена.", "Copy saved.")
            case .failure(let error):
                report(error)
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url): restore(url)
            case .failure(let error): report(error)
            }
        }
        .alert(title, isPresented: Binding(get: { message != nil }, set: {
            if !$0 { message = nil }
        })) {
            Button("OK") { message = nil }
        } message: {
            Text(message ?? "")
        }
    }

    @ViewBuilder private var controls: some View {
        Button(action: export) {
            Label(transferText("Сохранить копию сада", "Save garden copy"),
                  systemImage: "square.and.arrow.up")
        }
        .disabled(working || !canExport)
        Button { importing = true } label: {
            Label(transferText("Загрузить копию сада", "Import garden copy"),
                  systemImage: "square.and.arrow.down")
        }
        .disabled(working || !canRestore)
        if working { ProgressView() }
    }

    private var hint: some View {
        Text(transferText(
            "Сохраните файл в iCloud Drive и откройте его на другом устройстве в пустом саду с выключенной синхронизацией. Копия содержит фото, заметки и журнал без шифрования. Храните её в личной папке и открывайте только свои копии.",
            "Save to iCloud Drive and import on the other device into an empty garden with sync off. The copy contains unencrypted photos, notes and history. Keep it private and only open your own copies."
        ))
        .fixedSize(horizontal: false, vertical: true)
    }

    private func export() {
        garden.reload()
        guard canExport else { report(CopyProblem.changed); return }
        garden.advance()
        let snapshot = garden.state
        working = true
        document = nil
        Task {
            defer { working = false }
            do {
                let bytes = try await Task.detached(priority: .userInitiated) {
                    try GardenCopy.encode(snapshot)
                }.value
                guard canExport else { throw CopyProblem.changed }
                document = GardenCopyFile(bytes)
                exporting = true
            } catch { report(error) }
        }
    }

    private func restore(_ url: URL) {
        guard canRestore else { report(CopyProblem.changed); return }
        working = true
        Task {
            defer { working = false }
            do {
                let copy = try await Task.detached(priority: .userInitiated) {
                    try GardenCopy.read(url)
                }.value
                // Пока система загружала файл, можно было посадить растение,
                // принять приглашение или открыть импорт во втором окне.
                garden.reload()
                guard canRestore, Store.garden != nil else {
                    throw CopyProblem.changed
                }
                let previous = garden.state
                var state = copy.garden
                if !previous.owner.isEmpty { state.owner = previous.owner }
                garden.advance()
                state.rooms = state.rooms(at: garden.ticked)
                try copy.installPhotos {
                    garden.restore(state)
                    if garden.saveFailed {
                        garden.restore(previous)
                        throw CopyProblem.save
                    }
                }
                message = transferText(
                    "Сад перенесён. Исходная копия осталась в выбранной папке.",
                    "Garden imported. The original copy remains in the selected folder.")
            } catch { report(error) }
        }
    }

    private func report(_ error: Error) {
        guard (error as? CocoaError)?.code != .userCancelled else { return }
        message = (error as? CopyProblem)?.detail ?? error.localizedDescription
    }
}

private enum CopyProblem: Error {
    case large, invalid, photo, changed, save

    var detail: String {
        switch self {
        case .large:
            transferText("Слишком большая копия. Предел файла — 64 МиБ, снимка — 6 МиБ.",
                         "Copy too large. The file limit is 64 MiB, with up to 6 MiB per photo.")
        case .invalid:
            transferText("Нужна полная копия сада Sprout. Проверьте файл и его версию.",
                         "Select a complete Sprout garden copy. Check the file and version.")
        case .photo:
            transferText("Снимок недоступен, повреждён или отличается от местного. Проверьте загрузку фото.",
                         "A photo is missing, damaged or conflicts with a local file. Check photo downloads.")
        case .changed:
            transferText("Состояние сада изменилось. Для загрузки нужен пустой местный сад.",
                         "Garden status changed. Import requires an empty local garden.")
        case .save:
            transferText("Не удалось сохранить сад. Проверьте свободное место.",
                         "Could not save your garden. Check available storage.")
        }
    }
}

private struct GardenCopyFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let bytes: Data
    init(_ bytes: Data) { self.bytes = bytes }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents,
              data.count <= GardenCopy.limit else { throw CopyProblem.invalid }
        bytes = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: bytes)
    }
}

private struct GardenCopy: Codable {
    struct Photo: Codable {
        let name: String
        let bytes: Data
    }

    static let limit = 64 * 1024 * 1024
    private static let photoLimit = 6 * 1024 * 1024
    let sproutVersion: Int
    var garden: GardenState
    var photos: [Photo]

    static func encode(_ snapshot: GardenState) throws -> Data {
        var copy = GardenCopy(sproutVersion: 1, garden: snapshot, photos: [])
        copy.stripLocalFields()
        let names = try copy.checkedNames()
        var total = 0
        for name in names.sorted() {
            guard let url = Shots.url(name), Shots.has(name) else { throw CopyProblem.photo }
            let bytes = try readBytes(url, maximum: photoLimit)
            total += bytes.count
            guard total <= limit * 3 / 4 else { throw CopyProblem.large }
            try checkImage(bytes)
            copy.photos.append(Photo(name: name, bytes: bytes))
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        let data = try encoder.encode(copy)
        guard data.count <= limit else { throw CopyProblem.large }
        return data
    }

    static func read(_ url: URL) throws -> GardenCopy {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        var result: Result<Data, Error> = .failure(CopyProblem.invalid)
        var problem: NSError?
        NSFileCoordinator(filePresenter: nil).coordinate(
            readingItemAt: url, options: [], error: &problem
        ) { file in
            result = Result { try readBytes(file, maximum: limit) }
        }
        if let problem { throw problem }
        let data = try result.get()
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { input in
            let seconds = try input.singleValueContainer().decode(Double.self)
            guard abs(seconds) < 1e11 else { throw CopyProblem.invalid }
            return Date(timeIntervalSinceReferenceDate: seconds)
        }
        guard var copy = try? decoder.decode(Self.self, from: data),
              copy.sproutVersion == 1 else { throw CopyProblem.invalid }
        copy.stripLocalFields()
        var needed = try copy.checkedNames()
        for photo in copy.photos {
            guard needed.remove(photo.name) != nil else { throw CopyProblem.invalid }
            try checkImage(photo.bytes)
        }
        guard needed.isEmpty else { throw CopyProblem.photo }
        return copy
    }

    private static func readBytes(_ url: URL, maximum: Int) throws -> Data {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true,
              let size = values.fileSize, size > 0 else { throw CopyProblem.invalid }
        guard size <= maximum else { throw CopyProblem.large }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        guard let data = try handle.read(upToCount: size + 1),
              data.count == size else { throw CopyProblem.invalid }
        return data
    }

    private static func checkImage(_ data: Data) throws {
        guard data.count <= photoLimit else { throw CopyProblem.large }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetType(source) as String? == UTType.jpeg.identifier,
              CGImageSourceGetCount(source) == 1,
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int,
              let height = info[kCGImagePropertyPixelHeight] as? Int,
              (1...4096).contains(width), (1...4096).contains(height),
              CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 64
              ] as CFDictionary) != nil,
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete
        else { throw CopyProblem.photo }
    }

    private mutating func stripLocalFields() {
        garden.stamp = nil
        garden.climate = nil
        garden.season = nil
        func clear(_ plant: inout Plant) {
            plant.scan = nil
            plant.sensor = nil
            plant.source = nil
        }
        for r in garden.rooms.indices {
            for p in garden.rooms[r].plants.indices { clear(&garden.rooms[r].plants[p]) }
        }
        for a in garden.archive.indices { clear(&garden.archive[a].plant) }
    }

    private func checkedNames() throws -> Set<String> {
        let rooms = garden.rooms
        let plants = rooms.flatMap(\.plants) + garden.archive.map(\.plant)
        let names = Set(plants.flatMap(\.files))
        guard rooms.count <= 1000, plants.count <= 5000, garden.log.count <= 100_000,
              rooms.allSatisfy({ !$0.name.isEmpty && ($0.key.map { Family.safe($0) } ?? true) }),
              Set(rooms.map { $0.name.lowercased() }).count == rooms.count,
              Set(rooms.map { $0.key ?? Family.roomKey($0.name) }).count == rooms.count,
              Set(plants.map(\.id)).count == plants.count,
              names.allSatisfy({ Family.safe(file: $0) && $0.hasSuffix(".jpg") }),
              Set(names.map { $0.lowercased() }).count == names.count
        else { throw CopyProblem.invalid }
        var entries = Set<String>()
        for item in garden.log {
            guard Family.safe(item.plant), abs(item.when.timeIntervalSince1970) < 1e11,
                  (0...1).contains(item.left ?? 0),
                  entries.insert(item.id ?? Family.pourID(item)).inserted
            else { throw CopyProblem.invalid }
        }
        for plant in plants {
            guard Family.safe(plant.id), (0...1).contains(plant.moisture),
                  (0.01...10000).contains(plant.dryingDays),
                  (1...9999).contains(plant.addedOn.year ?? 0),
                  (1...12).contains(plant.addedOn.month ?? 0),
                  (1...31).contains(plant.addedOn.day ?? 0)
            else { throw CopyProblem.invalid }
            if let care = plant.care {
                var days: [Double] = [care.feedEvery ?? 0, care.repotEvery ?? 0, care.sinceFed, care.sinceRepot]
                days += (care.duties ?? [:]).values
                days += (care.dutiesSince ?? [:]).values
                guard days.allSatisfy({ (0...1e7).contains($0) }) else { throw CopyProblem.invalid }
            }
            if let traits = plant.plan?.traits {
                let colors = [traits.leaf, traits.pot, traits.flower, traits.variegation].compactMap { $0 }
                let levels = colors.flatMap { [$0.red, $0.green, $0.blue] }
                guard (0.1...3).contains(traits.density), (0.1...3).contains(traits.stretch),
                      levels.allSatisfy({ (0...255).contains($0) })
                else { throw CopyProblem.invalid }
            }
        }
        return names
    }

    /// Имена снимков сохраняются, чтобы при подключении к тому же саду
    /// iCloud не загрузить второй набор. Существующий файл не заменяем.
    func installPhotos(restore: () throws -> Void) throws {
        var created: [String] = []
        do {
            for photo in photos {
                guard let url = Shots.url(photo.name) else { throw CopyProblem.save }
                if Shots.has(photo.name) {
                    guard try Self.readBytes(url, maximum: Self.photoLimit) == photo.bytes
                    else { throw CopyProblem.photo }
                    continue
                }
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                        withIntermediateDirectories: true)
                let temp = url.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
                defer { try? FileManager.default.removeItem(at: temp) }
                try photo.bytes.write(to: temp, options: .withoutOverwriting)
                try FileManager.default.moveItem(at: temp, to: url)
                created.append(photo.name)
            }
            try restore()
        } catch {
            for file in created { Shots.drop(file) }
            throw error
        }
    }
}
