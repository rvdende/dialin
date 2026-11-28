import SwiftUI

/// A logged shot with the engine's advice for the next one.
struct ShotDetailView: View {
    let shot: LoggedShot
    @EnvironmentObject private var store: ShotStore

    /// Smallest meaningful move on this shot's grinder dial.
    private var grinderStep: Double { store.step(for: shot) }

    private var advice: Advice { store.advice(for: shot) }

    var body: some View {
        List {
            Section("Shot") {
                row("Style", shot.effectiveStyle.label)
                row("Grind", String(format: "%.1f", shot.grindSetting))
                row("Dose", String(format: "%.1f g", shot.doseG))
                row("Yield", String(format: "%.1f g", shot.yieldG))
                row("Ratio", String(format: "1:%.1f", shot.ratio))
                row("Time", String(format: "%.0f s", shot.brewTimeS))
                if let temp = shot.tempC {
                    row("Temperature", String(format: "%.1f °C", temp))
                }
                if let grinder = shot.grinderName {
                    row("Grinder", grinder)
                }
                row("Taste", shot.taste.label)
            }

            Section("Next shot") {
                if advice.dialedIn {
                    Label(advice.summary, systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                } else {
                    ForEach(Array(advice.adjustments.enumerated()), id: \.offset) { index, adjustment in
                        AdjustmentRow(
                            adjustment: adjustment,
                            isPrimary: index == 0,
                            suggestedSetting: suggestedGrind(
                                current: shot.grindSetting,
                                adjustment: adjustment,
                                step: grinderStep
                            )
                        )
                    }
                }
            }
        }
        .navigationTitle(shot.beanName.isEmpty ? "Shot" : shot.beanName)
        .inlineNavigationTitle()
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value).foregroundStyle(.secondary).monospacedDigit()
        }
    }
}

struct AdjustmentRow: View {
    let adjustment: Adjustment
    let isPrimary: Bool
    var suggestedSetting: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(title, systemImage: icon)
                    .font(isPrimary ? .headline : .subheadline)
                Spacer()
                if let setting = suggestedSetting {
                    Text("try \(setting, specifier: "%.1f")")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.tint)
                }
            }
            Text(adjustment.reason)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    private var title: String {
        switch (adjustment.parameter, adjustment.direction) {
        case (.grindSize, .decrease): "Grind finer"
        case (.grindSize, .increase): "Grind coarser"
        case (.yieldAmount, .decrease): "Shorter shot"
        case (.yieldAmount, .increase): "Longer shot"
        case (.temperature, .increase): "Raise temperature"
        case (.temperature, .decrease): "Lower temperature"
        }
    }

    private var icon: String {
        switch adjustment.parameter {
        case .grindSize: "dial.medium"
        case .yieldAmount: "scalemass"
        case .temperature: "thermometer.medium"
        }
    }
}
