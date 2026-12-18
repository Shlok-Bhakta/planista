import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var wipeKey = ""
    @State private var health: Health = .idle
    @State private var wipe: Wipe = .idle
    @State private var confirmWipe = false

    private let client = PlanistaClient()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("https://plans.example.com", text: Bindable(model).rootURLString)
                        .textContentType(.URL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Button("Check server") {
                        Task { await checkHealth() }
                    }
                    .disabled(model.rootURL == nil || health == .checking)

                    if health != .idle {
                        Text(health.label)
                            .foregroundStyle(health.tint)
                    }
                } header: {
                    Text("Server")
                } footer: {
                    Text("This is the Planista origin, with no path. Uploads go to that URL and come back as permalinks.")
                }

                Section {
                    TextField("Wipe key or URL", text: $wipeKey, axis: .vertical)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .lineLimit(2...4)
                        .font(.body.monospaced())

                    Button("Wipe every plan", role: .destructive) {
                        confirmWipe = true
                    }
                    .disabled(model.rootURL == nil || wipeKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || wipe == .working)

                    if wipe != .idle {
                        Text(wipe.label)
                            .foregroundStyle(wipe.tint)
                    }
                } header: {
                    Text("Reset")
                } footer: {
                    Text("Paste the current wipe token from the server logs, or the whole curl URL. Planista prints a new one every two minutes and the old one dies immediately.")
                }

                if !model.recents.isEmpty {
                    Section {
                        Button("Clear recent links", role: .destructive) {
                            model.clearRecents()
                        }
                    } header: {
                        Text("This phone")
                    } footer: {
                        Text("Clears the local list only. Permalinks on the server stay until a wipe.")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background { Backdrop() }
            .navigationTitle("Settings")
            .confirmationDialog(
                "Delete every plan on this server?",
                isPresented: $confirmWipe,
                titleVisibility: .visible
            ) {
                Button("Wipe server", role: .destructive) {
                    Task { await runWipe() }
                }
            } message: {
                Text("This cannot be undone. The key only works if it is still the current one.")
            }
        }
    }

    private func checkHealth() async {
        guard let root = model.rootURL else {
            health = .failed(PlanistaError.missingRoot.localizedDescription)
            return
        }
        health = .checking
        do {
            try await client.health(at: root)
            health = .ok
        } catch {
            health = .failed(error.localizedDescription)
        }
    }

    private func runWipe() async {
        guard let root = model.rootURL else {
            wipe = .failed(PlanistaError.missingRoot.localizedDescription)
            return
        }
        wipe = .working
        do {
            try await client.wipe(root: root, key: wipeKey)
            wipeKey = ""
            model.clearRecents()
            wipe = .ok
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        } catch {
            wipe = .failed(error.localizedDescription)
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }

    private enum Health: Equatable {
        case idle, checking, ok, failed(String)

        var label: String {
            switch self {
            case .idle: ""
            case .checking: "Checking…"
            case .ok: "Server is up."
            case .failed(let message): message
            }
        }

        var tint: Color {
            switch self {
            case .ok: .green
            case .failed: .red
            default: .secondary
            }
        }
    }

    private enum Wipe: Equatable {
        case idle, working, ok, failed(String)

        var label: String {
            switch self {
            case .idle: ""
            case .working: "Wiping…"
            case .ok: "Server wiped."
            case .failed(let message): message
            }
        }

        var tint: Color {
            switch self {
            case .ok: .green
            case .failed: .red
            default: .secondary
            }
        }
    }
}
