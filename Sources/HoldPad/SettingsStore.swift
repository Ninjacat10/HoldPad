import Combine
import Foundation
import HoldPadCore

/// Keeps the settings in memory and on disk.
final class SettingsStore: ObservableObject {
    @Published var settings: PadSettings

    private let file: URL
    private var saver: AnyCancellable?

    init(folder: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("HoldPad")) {
        file = folder.appendingPathComponent("settings.json")
        var loaded = PadSettings.firstRun
        if let data = try? Data(contentsOf: file) {
            do {
                loaded = try JSONDecoder().decode(PadSettings.self, from: data)
            } catch {
                // Never overwrite a file we could not read.
                let backup = folder.appendingPathComponent("settings-unreadable-\(Int(Date().timeIntervalSince1970)).json")
                try? FileManager.default.moveItem(at: file, to: backup)
                NSLog("HoldPad: settings could not be read and were moved to %@", backup.path)
            }
        }
        loaded.repair()
        settings = loaded
        saver = $settings.dropFirst().debounce(for: .seconds(0.4), scheduler: DispatchQueue.main)
            .sink { [weak self] in self?.save($0) }
    }

    func saveNow() { save(settings) }

    private func save(_ settings: PadSettings) {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(settings).write(to: file, options: .atomic)
        } catch {
            NSLog("HoldPad: settings could not be saved: %@", error.localizedDescription)
        }
    }
}
