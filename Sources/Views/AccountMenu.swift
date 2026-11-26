import SwiftUI

struct AccountMenu: View {
    @Environment(AppEnvironment.self) private var env
    @State private var confirmSignOut = false

    var body: some View {
        Menu {
            if let profile = env.auth.profile {
                Text(profile.displayName)
                if let email = profile.userName {
                    Text(email)
                }
                Divider()
            }
            Link("Amplicity-Netz", destination: Config.appURL)
            Button("Abmelden", role: .destructive) {
                confirmSignOut = true
            }
        } label: {
            Image(systemName: "person.crop.circle")
        }
        .confirmationDialog("Abmelden?", isPresented: $confirmSignOut) {
            Button("Abmelden", role: .destructive) {
                env.charge.reset()
                env.active.clear()
                env.auth.signOut()
            }
        } message: {
            Text("Eine laufende Ladung läuft am Ladepunkt weiter.")
        }
    }
}
