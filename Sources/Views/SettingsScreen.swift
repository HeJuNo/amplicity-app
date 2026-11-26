import SwiftUI

struct SettingsScreen: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("mapDefaultRadiusKM") private var defaultRadiusKM = 5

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
