import SwiftUI

/// Manage grinders and their dial step sizes.
struct GrindersView: View {
    @EnvironmentObject private var store: ShotStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach($store.grinders) { $grinder in
                        VStack(alignment: .leading, spacing: 6) {
                            TextField("Grinder name", text: $grinder.name)
                                .font(.headline)
                            HStack {
                                Text("Dial step")
                                Spacer()
                                Text("\(grinder.step, specifier: "%.2f")")
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                                Stepper("Dial step", value: $grinder.step, in: 0.05...5.0, step: 0.05)
                                    .labelsHidden()
                            }
                            .font(.subheadline)
                        }
                        .padding(.vertical, 2)
                    }
                    .onDelete { store.grinders.remove(atOffsets: $0) }

                    Button {
                        store.grinders.append(
                            Grinder(name: "Grinder \(store.grinders.count + 1)", step: ShotStore.fallbackStep)
                        )
                    } label: {
                        Label("Add grinder", systemImage: "plus")
                    }
                } footer: {
                    Text("Dial step is the smallest meaningful move on the grinder — "
                         + "advice like “grind finer” is translated into dial numbers with it.")
                }
            }
            .navigationTitle("Grinders")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
