import SwiftUI

/// Asks for a name and the person's consent before they can be recorded.
struct AddPersonSheet: View {
    let onAdd: (String) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var consentGiven = false
    @State private var isSaving = false
    @State private var errorMessage: String?
    @FocusState private var nameFocused: Bool

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Full name", text: $name)
                        .textContentType(.name)
                        .submitLabel(.done)
                        .focused($nameFocused)
                }
                Section {
                    Toggle(isOn: $consentGiven) {
                        Text("\(trimmedName.isEmpty ? "This person" : trimmedName) agrees to have their voice recorded and cloned")
                    }
                } header: {
                    Text("Consent")
                } footer: {
                    Text("Only record people who have agreed. Their recordings stay on your home server and can be deleted at any time.")
                }
                if let errorMessage {
                    Section {
                        Text(errorMessage).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Add person")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button("Add") { Task { await save() } }
                            .disabled(trimmedName.isEmpty || !consentGiven)
                    }
                }
            }
            .onAppear { nameFocused = true }
            .interactiveDismissDisabled(isSaving)
        }
        .presentationDetents([.medium, .large])
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            try await onAdd(trimmedName)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    AddPersonSheet { _ in }
}
