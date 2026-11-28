import Combine
import Foundation

/// A logged shot: the brew parameters plus context the core doesn't own
/// (when, which bean, how it tasted). Persisted as JSON; the Rust `Shot`
/// is rebuilt on demand for the engine.
struct LoggedShot: Identifiable, Codable {
    var id = UUID()
    var date = Date()
    var beanName: String
    var grindSetting: Double
    var doseG: Double
    var yieldG: Double
    var brewTimeS: Double
    var tempC: Double?
    var taste: TasteChoice

    var coreShot: Shot {
        Shot(
            grindSetting: grindSetting,
            doseG: doseG,
            yieldG: yieldG,
            brewTimeS: brewTimeS,
            tempC: tempC
        )
    }

    var advice: Advice {
        advise(shot: coreShot, taste: taste.coreTaste, targets: espressoTargets())
    }

    var ratio: Double {
        shotRatio(shot: coreShot)
    }
}

/// Codable mirror of the core `Taste` enum (UniFFI types aren't Codable).
enum TasteChoice: String, Codable, CaseIterable, Identifiable {
    case sour, balanced, bitter

    var id: String { rawValue }

    var coreTaste: Taste {
        switch self {
        case .sour: .sour
        case .balanced: .balanced
        case .bitter: .bitter
        }
    }

    var label: String {
        switch self {
        case .sour: "Sour / sharp"
        case .balanced: "Balanced"
        case .bitter: "Bitter / harsh"
        }
    }
}

@MainActor
final class ShotStore: ObservableObject {
    @Published private(set) var shots: [LoggedShot] = []

    private let fileURL: URL

    /// `fileURL` is injectable for tests; the default is the app's documents
    /// directory.
    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("shots.json")
        load()
    }

    func add(_ shot: LoggedShot) {
        shots.insert(shot, at: 0)
        save()
    }

    func delete(at offsets: IndexSet) {
        // Foundation-only (remove(atOffsets:) is a SwiftUI extension, and this
        // file must stand without SwiftUI so the model layer stays portable).
        for index in offsets.sorted(by: >) where shots.indices.contains(index) {
            shots.remove(at: index)
        }
        save()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([LoggedShot].self, from: data)
        else { return }
        shots = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(shots) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
