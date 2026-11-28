import SwiftUI

struct NewShotView: View {
    @EnvironmentObject private var store: ShotStore
    @Environment(\.dismiss) private var dismiss

    @State private var beanName = ""
    @State private var grindSetting = 12.0
    @State private var doseG = 18.0
    @State private var yieldG = 36.0
    @State private var brewTimeS = 28.0
    @State private var tempC: Double? = 93.0
    @State private var taste: TasteChoice = .balanced
    @State private var style: StyleChoice = .espresso
    @State private var grinderName: String?

    private var grinderStep: Double { store.step(forGrinderNamed: grinderName) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Bean") {
                    TextField("Bean name", text: $beanName)
                    Picker("Style", selection: $style) {
                        ForEach(StyleChoice.allCases) { choice in
                            Text(choice.label).tag(choice)
                        }
                    }
                    .pickerStyle(.segmented)
                    if !store.grinders.isEmpty {
                        Picker("Grinder", selection: $grinderName) {
                            Text("None").tag(String?.none)
                            ForEach(store.grinders) { grinder in
                                Text(grinder.name).tag(String?.some(grinder.name))
                            }
                        }
                    }
                    if let suggestion = store.startingGrind(
                        forBean: beanName, style: style, step: grinderStep
                    ), suggestion != grindSetting {
                        Button {
                            grindSetting = suggestion
                        } label: {
                            Label(
                                "Start at grind \(suggestion, specifier: "%.1f") (from this bean's history)",
                                systemImage: "wand.and.stars"
                            )
                        }
                    }
                }
                Section("Shot") {
                    numberRow("Grind setting", value: $grindSetting, step: grinderStep, format: "%.1f")
                    numberRow("Dose (g)", value: $doseG, step: 0.5, format: "%.1f")
                    numberRow("Yield (g)", value: $yieldG, step: 1.0, format: "%.1f")
                    numberRow("Time (s)", value: $brewTimeS, step: 1.0, format: "%.0f")
                }
                Section("Temperature") {
                    Toggle("Machine shows temperature", isOn: Binding(
                        get: { tempC != nil },
                        set: { tempC = $0 ? 93.0 : nil }
                    ))
                    if tempC != nil {
                        numberRow("Temp (°C)", value: Binding(
                            get: { tempC ?? 93.0 },
                            set: { tempC = $0 }
                        ), step: 0.5, format: "%.1f")
                    }
                }
                Section("How did it taste?") {
                    Picker("Taste", selection: $taste) {
                        ForEach(TasteChoice.allCases) { choice in
                            Text(choice.label).tag(choice)
                        }
                    }
                    .pickerStyle(.segmented)
                }
            }
            .navigationTitle("New Shot")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.add(LoggedShot(
                            beanName: beanName,
                            grindSetting: grindSetting,
                            doseG: doseG,
                            yieldG: yieldG,
                            brewTimeS: brewTimeS,
                            tempC: tempC,
                            taste: taste,
                            style: style,
                            grinderName: grinderName
                        ))
                        dismiss()
                    }
                }
            }
        }
    }

    private func numberRow(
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
}
