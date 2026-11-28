import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: ShotStore
    @State private var showingNewShot = false

    var body: some View {
        NavigationStack {
            Group {
                if store.shots.isEmpty {
                    ContentUnavailableView(
                        "No shots yet",
                        systemImage: "cup.and.saucer",
                        description: Text("Log your first shot and dialin will tell you what to adjust.")
                    )
                } else {
                    List {
                        ForEach(store.shots) { shot in
                            NavigationLink(value: shot.id) {
                                ShotRow(shot: shot)
                            }
                        }
                        .onDelete { store.delete(at: $0) }
                    }
                }
            }
            .navigationTitle("dialin")
            .navigationDestination(for: UUID.self) { id in
                if let shot = store.shots.first(where: { $0.id == id }) {
                    ShotDetailView(shot: shot)
                }
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingNewShot = true
                    } label: {
                        Label("New Shot", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingNewShot) {
                NewShotView()
            }
        }
    }
}

struct ShotRow: View {
    let shot: LoggedShot

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(shot.beanName.isEmpty ? "Unnamed bean" : shot.beanName)
                    .font(.headline)
                Spacer()
                if shot.advice.dialedIn {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                }
            }
            Text(
                "\(shot.doseG, specifier: "%.1f") g → \(shot.yieldG, specifier: "%.1f") g · "
                + "\(shot.brewTimeS, specifier: "%.0f") s · grind \(shot.grindSetting, specifier: "%.1f")"
            )
            .font(.subheadline)
            .foregroundStyle(.secondary)
            Text(shot.date, style: .date)
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }
}
