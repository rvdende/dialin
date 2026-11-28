// ShotStore persistence round-trip, run on macOS against the real Rust core.
import Foundation

@MainActor
func run() {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("dialin-store-test-\(UUID().uuidString)")
    try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let url = dir.appendingPathComponent("shots.json")

    let store = ShotStore(fileURL: url)
    assert(store.shots.isEmpty, "fresh store is empty")

    store.add(LoggedShot(
        beanName: "Test Roast", grindSetting: 14.0, doseG: 18.0, yieldG: 36.0,
        brewTimeS: 19.0, tempC: 93.0, taste: .sour
    ))
    store.add(LoggedShot(
        beanName: "Test Roast", grindSetting: 12.5, doseG: 18.0, yieldG: 36.0,
        brewTimeS: 28.0, tempC: 93.0, taste: .balanced
    ))

    // Reload from disk in a second store.
    let reloaded = ShotStore(fileURL: url)
    assert(reloaded.shots.count == 2, "both shots persisted")
    assert(reloaded.shots[0].grindSetting == 12.5, "newest first")
    assert(reloaded.shots[0].advice.dialedIn, "balanced shot is dialed in after reload")
    assert(!reloaded.shots[1].advice.dialedIn, "sour shot still needs work after reload")
    assert(reloaded.shots[1].ratio == 2.0, "ratio computed through FFI after reload")

    // Bean-history starting grind: latest dialed-in shot wins; unknown bean is nil.
    assert(reloaded.startingGrind(forBean: "Test Roast") == 12.5, "starting grind from dialed-in shot")
    assert(reloaded.startingGrind(forBean: "test roast") == 12.5, "bean lookup is case-insensitive")
    assert(reloaded.startingGrind(forBean: "Unknown Bean") == nil, "no history → nil")
    assert(reloaded.startingGrind(forBean: "  ") == nil, "blank name → nil")

    // Legacy JSON (saved before styles existed) still decodes, as espresso.
    let legacyJSON = """
    [{"id":"\(UUID().uuidString)","date":725846400.0,"beanName":"Old Bean",
      "grindSetting":13.0,"doseG":18.0,"yieldG":36.0,"brewTimeS":27.0,
      "tempC":93.0,"taste":"balanced"}]
    """.data(using: .utf8)!
    let legacyURL = dir.appendingPathComponent("legacy.json")
    try! legacyJSON.write(to: legacyURL)
    let legacyStore = ShotStore(fileURL: legacyURL)
    assert(legacyStore.shots.count == 1, "legacy shot decodes without style field")
    assert(legacyStore.shots[0].effectiveStyle == .espresso, "legacy style defaults to espresso")
    assert(legacyStore.shots[0].advice.dialedIn, "legacy shot judged by espresso targets")

    // Style-aware history: the same bean's espresso history must not leak
    // into a ristretto suggestion.
    assert(reloaded.startingGrind(forBean: "Test Roast", style: .ristretto) == nil,
           "no ristretto history for this bean")

    // Per-bean target overrides: the balanced 1:2 shot stops being dialed in
    // once this bean's espresso target is tightened to 1:1.5, and the override
    // persists across reload; clearing restores the default judgment.
    let balancedShot = reloaded.shots[0]
    assert(reloaded.advice(for: balancedShot).dialedIn, "default targets: dialed in")
    reloaded.setTargets(
        Targets(ratio: 1.5, timeLowS: 25, timeHighS: 32),
        forBean: "Test Roast", style: .espresso
    )
    assert(!reloaded.advice(for: balancedShot).dialedIn, "override targets: 1:2 is now too long")
    assert(reloaded.advice(for: balancedShot).adjustments[0].parameter == .yieldAmount,
           "override advice fixes yield")
    let reloaded2 = ShotStore(fileURL: url)
    assert(reloaded2.hasTargetOverride(forBean: "test roast", style: .espresso),
           "override persisted, case-insensitive")
    assert(!reloaded2.advice(for: balancedShot).dialedIn, "override applies after reload")
    reloaded2.clearTargets(forBean: "Test Roast", style: .espresso)
    assert(reloaded2.advice(for: balancedShot).dialedIn, "cleared override restores default")

    // Grinders: step lookup (case-insensitive), fallback, and persistence.
    assert(reloaded2.step(forGrinderNamed: nil) == ShotStore.fallbackStep, "nil grinder → fallback step")
    reloaded2.grinders.append(Grinder(name: "Niche Zero", step: 1.0))
    assert(reloaded2.step(forGrinderNamed: "niche zero") == 1.0, "grinder step lookup, case-insensitive")
    assert(reloaded2.step(forGrinderNamed: "Unknown") == ShotStore.fallbackStep, "unknown grinder → fallback")
    let reloaded3 = ShotStore(fileURL: url)
    assert(reloaded3.grinders.count == 1 && reloaded3.grinders[0].step == 1.0, "grinders persist")

    // Delete and confirm it sticks.
    reloaded.delete(at: IndexSet(integer: 0))
    let afterDelete = ShotStore(fileURL: url)
    assert(afterDelete.shots.count == 1, "delete persisted")

    try? FileManager.default.removeItem(at: dir)
    print("ShotStore persistence test passed")
}

MainActor.assumeIsolated { run() }
