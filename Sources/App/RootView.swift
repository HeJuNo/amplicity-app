import SwiftUI

struct RootView: View {
    @Environment(AppEnvironment.self) private var env
    @State private var showActiveCharge = false

    var body: some View {
        Group {
            if env.auth.isRestoring {
                ProgressView("Anmelden …")
            } else if env.auth.isSignedIn {
                signedIn
            } else {
                LoginView()
            }
        }
        .animation(.default, value: env.auth.isSignedIn)
        .task(id: env.auth.isSignedIn) {
            if env.auth.isSignedIn {
                await env.charge.resumeIfNeeded()
            }
        }
    }

    private var signedIn: some View {
        ZStack(alignment: .bottom) {
            TabView {
                MapScreen()
                    .tabItem { Label("Karte", systemImage: "map") }

                SessionsScreen()
                    .tabItem { Label("Sitzungen", systemImage: "bolt.horizontal") }

                PaymentsScreen()
                    .tabItem { Label("Zahlungen", systemImage: "creditcard") }
            }

            if env.charge.phase == .charging {
                Button {
                    showActiveCharge = true
                } label: {
                    HStack(spacing: 12) {
                        ProgressView()
                            .tint(.white)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Ladung läuft")
                                .font(.subheadline.weight(.semibold))
                            Text(env.charge.activeSession?.connectionID ?? "")
                                .font(.caption)
                                .opacity(0.8)
                        }
                        Spacer()
                        Text("Anzeigen")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(14)
                    .background(Color.accentColor.opacity(0.92), in: RoundedRectangle(cornerRadius: 14))
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 58)
                .accessibilityIdentifier("activeCharge.banner")
            }
        }
        .fullScreenCover(isPresented: $showActiveCharge) {
            ChargeScreen(deviceID: env.charge.activeSession?.connectionID ?? "", resume: true)
        }
    }
}
