import SwiftUI

struct AccountInfoScreen: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss

    @State private var profile: Profile?
    @State private var cards: [Card] = []
    @State private var sessions: PagedResponse<ChargeSession>?
    @State private var invoices: PagedResponse<Invoice>?
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                if isLoading && profile == nil {
                    Section {
                        HStack {
                            Spacer()
                            ProgressView("Kontodaten werden geladen …")
                            Spacer()
                        }
                    }
                }

                if let profile {
                    accountSection(profile)
                    personalSection(profile)
                    addressSection(profile)
                } else if !isLoading {
                    Section {
                        ContentUnavailableView(
                            "Keine Kontodaten",
                            systemImage: "person.crop.circle.badge.exclamationmark",
                            description: Text("Die Profildaten konnten nicht geladen werden.")
                        )
                    }
                }

                cardsSection
                activitySection

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                        Button("Erneut laden") {
                            Task { await load() }
                        }
                    }
                }

                appSection
            }
            .navigationTitle("Kontoinformationen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
            .refreshable { await load() }
            .task { await load() }
            .textSelection(.enabled)
        }
    }

    private func accountSection(_ profile: Profile) -> some View {
        Section("Konto") {
            LabeledContent("E-Mail / Benutzername") {
                value(profile.userName)
            }
            LabeledContent("Alternative E-Mail") {
                value(profile.alternativeEmail)
            }
            LabeledContent("Bevorzugte Sprache") {
                value(languageName(profile.language))
            }
            LabeledContent("Rolle") {
                value(rolesText)
            }
            if let expiry = env.auth.sessionExpiry {
                LabeledContent("Sitzung gültig bis") {
                    Text(Format.dateTime(expiry))
                }
            }
            if let customerID = cards.compactMap(\.customerId).first, !customerID.isEmpty {
                LabeledContent("Stripe-Kundennummer") {
                    Text(customerID)
                        .font(.footnote.monospaced())
                }
            }
        }
    }

    private func personalSection(_ profile: Profile) -> some View {
        Section("Persönliche Daten") {
            LabeledContent("Vorname") { value(profile.firstName) }
            LabeledContent("Nachname") { value(profile.lastName) }
            LabeledContent("Firma") { value(profile.companyName) }
            LabeledContent("Umsatzsteuer-ID") { value(profile.vatNumber) }
        }
    }

    private func addressSection(_ profile: Profile) -> some View {
        Section("Adresse") {
            LabeledContent("Adresse") { value(profile.address) }
            LabeledContent("Postleitzahl") { value(profile.postCode) }
            LabeledContent("Stadt") { value(profile.city) }
            LabeledContent("Land") { value(profile.country) }
        }
    }

    private var cardsSection: some View {
        Section("Zahlungsmittel") {
            if cards.isEmpty {
                Text("Keine Karte hinterlegt.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(cards) { card in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(card.displayName)
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            if card.preferred == true {
                                Text("Bevorzugt")
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.accentColor.opacity(0.15), in: Capsule())
                            }
                        }

                        HStack(spacing: 12) {
                            if let type = cardTypeName(card.cardType) {
                                Text(type)
                            }
                            if let month = card.expMonth, let year = card.expYear {
                                Text(String(format: "Gültig bis %02d/%02d", month, year % 100))
                            }
                            if let provider = card.paymentProvider, !provider.isEmpty {
                                Text(provider)
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private var activitySection: some View {
        Section("Aktivität") {
            LabeledContent("Ladevorgänge") {
                if let sessions {
                    Text("\(sessions.totalCount)")
                } else {
                    Text("–")
                }
            }
            if let last = sessions?.data.first {
                lastSessionRow(last)
            }

            LabeledContent("Rechnungen") {
                if let invoices {
                    Text("\(invoices.totalCount)")
                } else {
                    Text("–")
                }
            }
            if let last = invoices?.data.first {
                lastInvoiceRow(last)
            }
        }
    }

    private func lastSessionRow(_ session: ChargeSession) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Letzter Ladevorgang")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                Text(session.deviceId + (session.connectorId.map { " · Stecker \($0)" } ?? ""))
                    .font(.subheadline.weight(.semibold))
                Spacer()
                StatusBadge(status: session.lastStatus)
            }

            HStack(spacing: 12) {
                if let start = session.chargeStartDate {
                    Text(Format.dateTime(start))
                }
                if let energy = session.consumptionValue {
                    Text(Format.energyKWh(energy))
                }
                Spacer()
                Text(Format.currency(session.total, code: session.currency ?? "EUR"))
                    .monospacedDigit()
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    private func lastInvoiceRow(_ invoice: Invoice) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Letzte Rechnung")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                Text(invoice.description ?? "Ladevorgang")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Text(Format.currency(invoice.total, code: invoice.currency ?? "EUR"))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }

            HStack {
                if let date = invoice.createDate {
                    Text(Format.dateTime(date))
                }
                Spacer()
                Text(invoice.isPaid ? "Bezahlt" : "Offen")
                    .foregroundStyle(invoice.isPaid ? .green : .orange)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    private var appSection: some View {
        Section("App") {
            LabeledContent("Version", value: appVersion)
            LabeledContent("Datenquelle") {
                Link("Amplicity", destination: Config.appURL)
            }
        }
    }

    private var rolesText: String? {
        let roles = env.auth.sessionRoles
        guard !roles.isEmpty else { return nil }
        return roles.map { role in
            switch role {
            case "ROLE_USER": "Benutzer"
            case "ROLE_ADMIN": "Administrator"
            case "ROLE_SUPER_ADMIN": "Super-Administrator"
            default: role
            }
        }
        .joined(separator: ", ")
    }

    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "–"
        return "\(version) (\(build))"
    }

    private func languageName(_ code: String?) -> String? {
        switch code?.lowercased() {
        case "de": "Deutsch"
        case "en": "Englisch"
        default: code
        }
    }

    private func cardTypeName(_ type: String?) -> String? {
        switch type?.lowercased() {
        case "debit": "Debitkarte"
        case "credit": "Kreditkarte"
        default: nil
        }
    }

    private func value(_ text: String?) -> some View {
        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return Text(trimmed.isEmpty ? "Nicht hinterlegt" : trimmed)
            .foregroundStyle(trimmed.isEmpty ? Color.secondary : Color.primary)
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }

        if profile == nil {
            profile = env.auth.profile
        }

        let freshProfile = try? await env.api.profile()
        let freshCards = try? await env.api.cards()
        let freshSessions = try? await env.api.sessions(page: 0)
        let freshInvoices = try? await env.api.invoices(page: 0)

        if let freshProfile {
            profile = freshProfile
        }
        if let freshCards {
            cards = freshCards
        }
        if let freshSessions {
            sessions = freshSessions
        }
        if let freshInvoices {
            invoices = freshInvoices
        }

        if freshProfile == nil, freshCards == nil, freshSessions == nil, freshInvoices == nil {
            errorMessage = "Kontodaten konnten nicht geladen werden."
        } else {
            errorMessage = nil
        }
    }
}
