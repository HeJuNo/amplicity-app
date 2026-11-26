import SwiftUI

struct SettingsScreen: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("mapDefaultRadiusKM") private var defaultRadiusKM = 5

    private let options = [1, 2, 5, 10, 20, 50]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Standard-Zoom", selection: $defaultRadiusKM) {
                        ForEach(options, id: \.self) { kilometers in
                            Text("\(kilometers) km").tag(kilometers)
                        }
                    }
                    .accessibilityIdentifier("settings.zoom")
                } header: {
                    Text("Karte")
                } footer: {
                    Text("Umkreis um den aktuellen Standort beim Öffnen der Karte und beim Zentrieren.")
                }
            }
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
    }
}
