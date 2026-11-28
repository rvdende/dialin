import Charts
import SwiftUI

/// Dial-in history for one bean: grind and brew time across shots, with taste
/// as a diverging encoding (warm = under-extracted, cool = over-extracted,
/// neutral = balanced; symbol shapes carry the same identity for CVD/print).
struct BeanTrendsView: View {
    let beanName: String
    @EnvironmentObject private var store: ShotStore
    @State private var style: StyleChoice = .espresso

    private var shots: [LoggedShot] {
        store.shots
            .filter {
                $0.beanName.caseInsensitiveCompare(beanName) == .orderedSame
                    && $0.effectiveStyle == style
            }
            .sorted { $0.date < $1.date }
    }

    private var targets: Targets { store.targets(forBean: beanName, style: style) }

    /// Binds one field of this bean+style's targets, writing back as an override.
    private func targetBinding(_ keyPath: WritableKeyPath<Targets, Double>) -> Binding<Double> {
        Binding(
            get: { store.targets(forBean: beanName, style: style)[keyPath: keyPath] },
            set: { newValue in
                var t = store.targets(forBean: beanName, style: style)
                t[keyPath: keyPath] = newValue
                // Keep the time window well-formed.
                if t.timeLowS > t.timeHighS {
                    if keyPath == \.timeLowS { t.timeHighS = t.timeLowS } else { t.timeLowS = t.timeHighS }
                }
                store.setTargets(t, forBean: beanName, style: style)
            }
        )
    }

    var body: some View {
        List {
            Section {
                Picker("Style", selection: $style) {
                    ForEach(StyleChoice.allCases) { choice in
                        Text(choice.label).tag(choice)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section {
                targetRow("Ratio", value: targetBinding(\.ratio), step: 0.1, format: "1:%.1f")
                targetRow("Time from (s)", value: targetBinding(\.timeLowS), step: 1.0, format: "%.0f")
                targetRow("Time to (s)", value: targetBinding(\.timeHighS), step: 1.0, format: "%.0f")
                if store.hasTargetOverride(forBean: beanName, style: style) {
                    Button("Reset to \(style.label) defaults") {
                        store.clearTargets(forBean: beanName, style: style)
                    }
                }
            } header: {
                Text("Targets")
            } footer: {
                Text("Tuned per bean and style; advice for this bean's shots uses these.")
            }

            if shots.isEmpty {
                Section {
                    Text("No \(style.label.lowercased()) shots logged for this bean yet.")
                        .foregroundStyle(.secondary)
                }
            } else {
                Section {
                    HStack {
                        stat("Shots", "\(shots.count)")
                        Divider()
                        stat("Dialed in", "\(shots.filter { store.advice(for: $0).dialedIn }.count)")
                        Divider()
                        if let grind = store.startingGrind(forBean: beanName, style: style) {
                            stat("Next grind", String(format: "%.1f", grind))
                        }
                    }
                }

                Section("Grind setting") {
                    Chart(shots) { shot in
                        LineMark(
                            x: .value("Date", shot.date),
                            y: .value("Grind", shot.grindSetting)
                        )
                        .foregroundStyle(Color.gray.opacity(0.35))
                        .lineStyle(StrokeStyle(lineWidth: 2))
                        PointMark(
                            x: .value("Date", shot.date),
                            y: .value("Grind", shot.grindSetting)
                        )
                        .foregroundStyle(by: .value("Taste", shot.taste.label))
                        .symbol(by: .value("Taste", shot.taste.label))
                        .symbolSize(90)
                    }
                    .tasteScales()
                    .chartYScale(domain: .automatic(includesZero: false))
                    .frame(height: 190)
                    .padding(.vertical, 6)
                }

                Section("Brew time") {
                    Chart {
                        RectangleMark(
                            yStart: .value("Target low", targets.timeLowS),
                            yEnd: .value("Target high", targets.timeHighS)
                        )
                        .foregroundStyle(Color.gray.opacity(0.12))
                        ForEach(shots) { shot in
                            LineMark(
                                x: .value("Date", shot.date),
                                y: .value("Seconds", shot.brewTimeS)
                            )
                            .foregroundStyle(Color.gray.opacity(0.35))
                            .lineStyle(StrokeStyle(lineWidth: 2))
                            PointMark(
                                x: .value("Date", shot.date),
                                y: .value("Seconds", shot.brewTimeS)
                            )
                            .foregroundStyle(by: .value("Taste", shot.taste.label))
                            .symbol(by: .value("Taste", shot.taste.label))
                            .symbolSize(90)
                        }
                    }
                    .tasteScales()
                    .chartYScale(domain: .automatic(includesZero: false))
                    .frame(height: 190)
                    .padding(.vertical, 6)
                }
            }
        }
        .navigationTitle(beanName)
        .inlineNavigationTitle()
        .onAppear {
            if let latest = store.shots.first(where: {
                $0.beanName.caseInsensitiveCompare(beanName) == .orderedSame
            }) {
                style = latest.effectiveStyle
            }
        }
    }

    private func targetRow(
        _ label: String,
        value: Binding<Double>,
        step: Double,
        format: String
    ) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(String(format: format, value.wrappedValue))
                .monospacedDigit()
                .foregroundStyle(.secondary)
            Stepper(label, value: value, step: step)
                .labelsHidden()
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title3.weight(.semibold)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// Diverging taste encoding, CVD-validated (#E8590C / gray / #0A84FF, ΔE ≥ 31
// protan between poles) with symbol shapes as the secondary channel.
private extension View {
    func tasteScales() -> some View {
        self
            .chartForegroundStyleScale([
                TasteChoice.sour.label: Color(red: 0.910, green: 0.349, blue: 0.047),
                TasteChoice.balanced.label: Color.gray,
                TasteChoice.bitter.label: Color(red: 0.039, green: 0.518, blue: 1.0),
            ])
            .chartSymbolScale([
                TasteChoice.sour.label: BasicChartSymbolShape.triangle,
                TasteChoice.balanced.label: BasicChartSymbolShape.circle,
                TasteChoice.bitter.label: BasicChartSymbolShape.square,
            ])
    }
}
