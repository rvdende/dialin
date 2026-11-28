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

    private let fileURL: URL = {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("shots.json")
    }()

    init() {
        load()
    }

    func add(_ shot: LoggedShot) {
        shots.insert(shot, at: 0)
        save()
    }

    func delete(at offsets: IndexSet) {
        shots.remove(atOffsets: offsets)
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
