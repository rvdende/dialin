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
    /// Optional so shots saved before styles existed still decode (as espresso).
    var style: StyleChoice?
    /// Which grinder produced this shot; optional for the same legacy reason.
    var grinderName: String?

    var effectiveStyle: StyleChoice { style ?? .espresso }

    var targets: Targets { targetsFor(style: effectiveStyle.coreStyle) }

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
        advise(shot: coreShot, taste: taste.coreTaste, targets: targets)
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

/// Codable mirror of the core `BrewStyle` enum.
enum StyleChoice: String, Codable, CaseIterable, Identifiable {
    case ristretto, espresso, lungo

    var id: String { rawValue }

    var coreStyle: BrewStyle {
        switch self {
        case .ristretto: .ristretto
        case .espresso: .espresso
        case .lungo: .lungo
        }
    }

    var label: String {
        switch self {
        case .ristretto: "Ristretto"
        case .espresso: "Espresso"
        case .lungo: "Lungo"
        }
    }
}

/// User-tuned brew targets for one bean + style, overriding the style default.
struct TargetOverride: Codable, Equatable {
    var ratio: Double
    var timeLowS: Double
    var timeHighS: Double

    var coreTargets: Targets {
        Targets(ratio: ratio, timeLowS: timeLowS, timeHighS: timeHighS)
    }

    init(_ targets: Targets) {
        ratio = targets.ratio
        timeLowS = targets.timeLowS
        timeHighS = targets.timeHighS
    }
}

/// A grinder and the smallest meaningful move on its dial.
struct Grinder: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var step: Double
}

@MainActor
final class ShotStore: ObservableObject {
    @Published private(set) var shots: [LoggedShot] = []
    /// Keyed by `overrideKey(bean:style:)`.
    @Published private(set) var targetOverrides: [String: TargetOverride] = [:]
    @Published var grinders: [Grinder] = [] {
        didSet { if grinders != oldValue { saveGrinders() } }
    }

    static let fallbackStep = 0.5

    private let fileURL: URL
    private let targetsURL: URL
    private let grindersURL: URL

    /// `fileURL` is injectable for tests; the default is the app's documents
    /// directory. Target overrides live beside it.
    init(fileURL: URL? = nil) {
        let shotsURL = fileURL ?? FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("shots.json")
        self.fileURL = shotsURL
        self.targetsURL = shotsURL.deletingLastPathComponent()
            .appendingPathComponent("targets.json")
        self.grindersURL = shotsURL.deletingLastPathComponent()
            .appendingPathComponent("grinders.json")
        load()
    }

    // MARK: Grinders

    /// Dial step for a named grinder; the fallback when unknown or unnamed.
    func step(forGrinderNamed name: String?) -> Double {
        guard let name else { return Self.fallbackStep }
        return grinders.first {
            $0.name.caseInsensitiveCompare(name) == .orderedSame
        }?.step ?? Self.fallbackStep
    }

    func step(for shot: LoggedShot) -> Double {
        step(forGrinderNamed: shot.grinderName)
    }

    // MARK: Targets

    private func overrideKey(bean: String, style: StyleChoice) -> String {
        "\(bean.trimmingCharacters(in: .whitespaces).lowercased())|\(style.rawValue)"
    }

    /// Effective targets for a bean + style: the user's override when set,
    /// otherwise the style default.
    func targets(forBean bean: String, style: StyleChoice) -> Targets {
        targetOverrides[overrideKey(bean: bean, style: style)]?.coreTargets
            ?? targetsFor(style: style.coreStyle)
    }

    func setTargets(_ targets: Targets, forBean bean: String, style: StyleChoice) {
        targetOverrides[overrideKey(bean: bean, style: style)] = TargetOverride(targets)
        saveTargets()
    }

    func clearTargets(forBean bean: String, style: StyleChoice) {
        targetOverrides.removeValue(forKey: overrideKey(bean: bean, style: style))
        saveTargets()
    }

    func hasTargetOverride(forBean bean: String, style: StyleChoice) -> Bool {
        targetOverrides[overrideKey(bean: bean, style: style)] != nil
    }

    /// Advice for a logged shot under that bean's effective targets.
    func advice(for shot: LoggedShot) -> Advice {
        advise(
            shot: shot.coreShot,
            taste: shot.taste.coreTaste,
            targets: targets(forBean: shot.beanName, style: shot.effectiveStyle)
        )
    }

    func add(_ shot: LoggedShot) {
        shots.insert(shot, at: 0)
        save()
    }

    /// Where to set the grinder for this bean and style, from its logged
    /// history (prefers the latest dialed-in shot; otherwise applies engine
    /// advice to the latest attempt). `nil` with no matching history.
    func startingGrind(
        forBean name: String,
        style: StyleChoice = .espresso,
        step: Double = 0.5
    ) -> Double? {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        let history = shots
            .filter {
                $0.beanName.caseInsensitiveCompare(trimmed) == .orderedSame
                    && $0.effectiveStyle == style
            }
            .map { TastedShot(shot: $0.coreShot, taste: $0.taste.coreTaste) }
        guard !history.isEmpty else { return nil }
        return suggestStartingGrind(
            history: history,
            targets: targets(forBean: trimmed, style: style),
            step: step
        )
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
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([LoggedShot].self, from: data) {
            shots = decoded
        }
        if let data = try? Data(contentsOf: targetsURL),
           let decoded = try? JSONDecoder().decode([String: TargetOverride].self, from: data) {
            targetOverrides = decoded
        }
        if let data = try? Data(contentsOf: grindersURL),
           let decoded = try? JSONDecoder().decode([Grinder].self, from: data) {
            grinders = decoded
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(shots) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    private func saveTargets() {
        guard let data = try? JSONEncoder().encode(targetOverrides) else { return }
        try? data.write(to: targetsURL, options: .atomic)
    }

    private func saveGrinders() {
        guard let data = try? JSONEncoder().encode(grinders) else { return }
        try? data.write(to: grindersURL, options: .atomic)
    }
}
