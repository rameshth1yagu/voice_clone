import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var testResult: String?
    @State private var testSucceeded = false
    @State private var isTesting = false

    var body: some View {
        @Bindable var appState = appState

        NavigationStack {
            Form {
                Section {
                    TextField("http://192.168.5.40:8000", text: $appState.serverURLString)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Access key", text: $appState.apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Your voice server")
                } footer: {
                    if !appState.serverIsOnLocalNetwork {
                        Label("This address isn't on your home network. Recordings would leave your Wi-Fi.", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    } else {
                        Text("Recordings are sent only to this address on your home Wi-Fi. The access key is printed by the server when it starts.")
                    }
                }
                .disabled(appState.demoMode)

                Section {
                    Button {
                        Task { await testConnection() }
                    } label: {
                        HStack {
                            Text("Test connection")
                            Spacer()
                            if isTesting { ProgressView() }
                        }
                    }
                    .disabled(isTesting)

                    if let testResult {
                        Label(testResult, systemImage: testSucceeded ? "checkmark.circle.fill" : "xmark.octagon.fill")
                            .foregroundStyle(testSucceeded ? .green : .red)
                            .font(.footnote)
                    }
                }

                Section {
                    Toggle("Demo mode", isOn: $appState.demoMode)
                } footer: {
                    Text("Try the app without the server. People and recordings are kept in memory on this phone only and disappear when the app closes. Voices can't be generated.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onChange(of: appState.connectionID) { testResult = nil }
        }
    }

    private func testConnection() async {
        isTesting = true
        defer { isTesting = false }
        do {
            let health = try await appState.service.checkHealth()
            testSucceeded = true
            testResult = ["Connected", health.model, health.device].compactMap { $0 }.joined(separator: " · ")
        } catch {
            testSucceeded = false
            testResult = error.localizedDescription
        }
    }
}

#Preview {
    SettingsView().environment(AppState())
}
