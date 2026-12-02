import SwiftUI

/// Home screen: everyone whose voice is being collected.
struct PeopleListView: View {
    @Environment(AppState.self) private var appState

    @State private var people: [Person] = []
    @State private var hasLoaded = false
    @State private var errorMessage: String?
    @State private var showingAddPerson = false
    @State private var showingSettings = false
    @State private var personToDelete: Person?

    var body: some View {
        NavigationStack {
            List {
                if appState.demoMode {
                    Label("Demo mode: nothing is saved and voices can't be generated.", systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                ForEach(people) { person in
                    NavigationLink(value: person) {
                        PersonRow(person: person)
                    }
                    .swipeActions {
                        Button("Delete", role: .destructive) { personToDelete = person }
                    }
                }
            }
            .contentMargins(.bottom, 96, for: .scrollContent)
            .overlay {
                if hasLoaded && people.isEmpty {
                    ContentUnavailableView(
                        "No people yet",
                        systemImage: "person.2.wave.2",
                        description: Text("Tap + to add someone, then record their voice.")
                    )
                }
            }
            .overlay(alignment: .bottomTrailing) {
                FloatingActionButton(systemImage: "plus", accessibilityLabel: "Add person") {
                    showingAddPerson = true
                }
            }
            .navigationTitle("People")
            .navigationDestination(for: Person.self) { person in
                PersonDetailView(person: person, service: appState.service)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingSettings = true } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .refreshable { await load() }
            .onAppear { Task { await load() } }
            .onChange(of: appState.connectionID) { Task { await load() } }
            .sheet(isPresented: $showingAddPerson) {
                AddPersonSheet { name in
                    let person = try await appState.service.addPerson(name: name, consentGiven: true)
                    people.append(person)
                }
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
            .confirmationDialog(
                "Delete \(personToDelete?.name ?? "")?",
                isPresented: Binding(get: { personToDelete != nil }, set: { if !$0 { personToDelete = nil } }),
                titleVisibility: .visible,
                presenting: personToDelete
            ) { person in
                Button("Delete person and all recordings", role: .destructive) {
                    Task { await delete(person) }
                }
            } message: { _ in
                Text("Their recordings and cloned voice are removed from the server. This can't be undone.")
            }
            .errorAlert($errorMessage)
        }
    }

    private func load() async {
        do {
            people = try await appState.service.listPeople()
        } catch {
            errorMessage = error.localizedDescription
        }
        hasLoaded = true
    }

    private func delete(_ person: Person) async {
        do {
            try await appState.service.deletePerson(id: person.id)
            people.removeAll { $0.id == person.id }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct PersonRow: View {
    let person: Person

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(person: person)
            VStack(alignment: .leading, spacing: 2) {
                Text(person.name).font(.headline)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private var subtitle: String {
        switch person.sampleCount {
        case 0: "No recordings yet"
        case 1: "1 recording · \(person.totalSeconds.clockString)"
        default: "\(person.sampleCount) recordings · \(person.totalSeconds.clockString)"
        }
    }
}

#Preview {
    PeopleListView().environment(AppState())
}
