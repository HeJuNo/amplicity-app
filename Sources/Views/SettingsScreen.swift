import SwiftUI

struct SettingsScreen: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("mapDefaultRadiusKM") private var defaultRadiusKM = 5
    @State private var shareError: String?

    private let options = [1, 2, 5, 10, 20, 50]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(options, id: \.self) { kilometers in
                        Button {
                            defaultRadiusKM = kilometers
                        } label: {
                            HStack {
                                Text("\(kilometers) km")
                                    .foregroundStyle(.primary)
                                Spacer()
                                if defaultRadiusKM == kilometers {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                        }
                        .accessibilityIdentifier("settings.zoom.\(kilometers)")
                    }
                } header: {
                    Text("Standard-Zoom")
                } footer: {
                    Text("Umkreis um den aktuellen Standort beim Öffnen der Karte und beim Zentrieren.")
                }

                Section {
                    Button {
                        shareDiagnostics()
                    } label: {
                        Label("Diagnose-Protokoll teilen", systemImage: "square.and.arrow.up")
                    }
                    .accessibilityIdentifier("settings.shareLog")
                } header: {
                    Text("Diagnose")
                } footer: {
                    Text("Enthält technische Ereignisse und Fehlermeldungen der letzten Zeit – keine Passwörter, Tokens oder vollständigen Kartendaten.")
                }

            }
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
            .alert("Protokoll nicht verfügbar", isPresented: Binding(
                get: { shareError != nil },
                set: { if !$0 { shareError = nil } }
            )) {
                Button("OK", role: .cancel) { shareError = nil }
            } message: {
                Text(shareError ?? "")
            }
        }
    }

    private func shareDiagnostics() {
        let urls = DebugLog.shared.exportURLs()
        guard !urls.isEmpty else {
            Log.share.error("diagnostics: no log file")
            shareError = "Es liegt noch kein Protokoll vor."
            return
        }
        Log.share.info("diagnostics: sharing \(urls.count) log file(s)")
        guard SharePresenter.present(items: urls, subject: "LadePilot Diagnose") else {
            Log.share.error("diagnostics: share sheet could not be presented")
            shareError = "Die Teilen-Ansicht konnte nicht geöffnet werden."
            return
        }
    }
}
