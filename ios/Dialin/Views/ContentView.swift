import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: ShotStore
    @State private var showingNewShot = false
    @State private var showingGrinders = false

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
                        ForEach(beanGroups, id: \.name) { group in
                            Section {
                                ForEach(group.shots) { shot in
                                    NavigationLink(value: shot.id) {
                                        ShotRow(shot: shot, dialedIn: store.advice(for: shot).dialedIn)
                                    }
                                }
                                .onDelete { offsets in
                                    delete(offsets, in: group)
                                }
                            } header: {
                                HStack {
                                    Text(group.name)
                                    Spacer()
                                    NavigationLink(value: group.name) {
                                        Label("Trends", systemImage: "chart.xyaxis.line")
                                            .font(.caption)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("dialin")
            .navigationDestination(for: UUID.self) { id in
                if let shot = store.shots.first(where: { $0.id == id }) {
                    ShotDetailView(shot: shot)
                }
            }
            .navigationDestination(for: String.self) { beanName in
                BeanTrendsView(beanName: beanName)
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingNewShot = true
                    } label: {
                        Label("New Shot", systemImage: "plus")
                    }
                }
                ToolbarItem(placement: .secondaryAction) {
                    Button {
                        showingGrinders = true
                    } label: {
                        Label("Grinders", systemImage: "dial.medium")
                    }
                }
            }
            .sheet(isPresented: $showingNewShot) {
                NewShotView()
            }
            .sheet(isPresented: $showingGrinders) {
                GrindersView()
            }
        }
    }

    private struct BeanGroup {
        let name: String
        let shots: [LoggedShot]
    }

    /// Shots grouped per bean (case-insensitive), beans with the newest
    /// activity first; shots within a group stay newest-first.
    private var beanGroups: [BeanGroup] {
        let grouped = Dictionary(grouping: store.shots) { shot in
            shot.beanName.isEmpty ? "Unnamed bean" : shot.beanName.lowercased()
        }
        return grouped.values
            .map { shots in
                BeanGroup(
                    name: shots[0].beanName.isEmpty ? "Unnamed bean" : shots[0].beanName,
                    shots: shots
                )
            }
            .sorted { ($0.shots.first?.date ?? .distantPast) > ($1.shots.first?.date ?? .distantPast) }
    }

    private func delete(_ offsets: IndexSet, in group: BeanGroup) {
        let ids = offsets.map { group.shots[$0].id }
        let indices = IndexSet(store.shots.enumerated()
            .filter { ids.contains($0.element.id) }
            .map(\.offset))
        store.delete(at: indices)
    }
}

struct ShotRow: View {
    let shot: LoggedShot
    let dialedIn: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(shot.beanName.isEmpty ? "Unnamed bean" : shot.beanName)
                    .font(.headline)
                Spacer()
                if dialedIn {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                }
            }
            Text("\(shot.doseG, specifier: "%.1f") g → \(shot.yieldG, specifier: "%.1f") g · \(shot.brewTimeS, specifier: "%.0f") s · grind \(shot.grindSetting, specifier: "%.1f")")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(shot.date, style: .date)
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }
}
