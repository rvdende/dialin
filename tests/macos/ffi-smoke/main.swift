// FFI smoke test: exercises the UniFFI-generated Swift bindings against the
// real Rust dylib on macOS. Mirrors the core engine tests from the Swift side.
// Run via scripts/verify.sh.
import Foundation

var exitCode: Int32 = 0

func check(_ condition: Bool, _ label: String) {
    if condition {
        print("ok   \(label)")
    } else {
        print("FAIL \(label)")
        exitCode = 1
    }
}

// Sour + fast shot → grind much finer, concrete suggestion.
let sourFast = Shot(grindSetting: 14.0, doseG: 18.0, yieldG: 36.0, brewTimeS: 19.0, tempC: 93.0)
let advice1 = advise(shot: sourFast, taste: .sour, targets: espressoTargets())
check(!advice1.dialedIn, "sour+fast is not dialed in")
check(advice1.adjustments.first?.parameter == .grindSize, "first fix is grind")
check(advice1.adjustments.first?.direction == .decrease, "direction is finer")
check(advice1.adjustments.first?.magnitude == .large, "magnitude is large")
check(
    suggestedGrind(current: 14.0, adjustment: advice1.adjustments[0], step: 0.5) == 12.5,
    "suggested grind is 12.5"
)

// Balanced, in-range shot → dialed in.
let good = Shot(grindSetting: 12.0, doseG: 18.0, yieldG: 36.0, brewTimeS: 28.0, tempC: 93.0)
let advice2 = advise(shot: good, taste: .balanced, targets: espressoTargets())
check(advice2.dialedIn, "balanced in-range shot is dialed in")
check(shotRatio(shot: good) == 2.0, "ratio is 1:2")

// Ratio way off → yield fixed first, even when sour.
let longShot = Shot(grindSetting: 12.0, doseG: 18.0, yieldG: 54.0, brewTimeS: 28.0, tempC: nil)
let advice3 = advise(shot: longShot, taste: .sour, targets: espressoTargets())
check(advice3.adjustments.first?.parameter == .yieldAmount, "ratio fixed before grind")

// Styles judge the same shot differently.
check(!advise(shot: good, taste: .balanced, targets: targetsFor(style: .ristretto)).dialedIn,
      "1:2 is not a dialed-in ristretto")

// History-based starting grind round-trips through the FFI.
let history = [TastedShot(shot: sourFast, taste: .sour)]
check(suggestStartingGrind(history: history, targets: espressoTargets(), step: 0.5) == 12.5,
      "starting grind applies advice to history")

print(exitCode == 0 ? "FFI smoke test passed" : "FFI smoke test FAILED")
exit(exitCode)
