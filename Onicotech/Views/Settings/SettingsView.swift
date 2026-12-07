import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var authManager: AuthenticationManager
    @EnvironmentObject var salonManager: SalonManager
    @State private var showingLogoutAlert = false
    @State private var isUpdatingBiometrics = false
    @State private var biometricErrorMessage: String? = nil
    @State private var showingBiometricError = false
    
    private var roleBadgeTitle: String {
        if authManager.user?.isSuperadmin == true { return "SUPERADMIN" }
        return salonManager.isOwner ? "TITOLARE" : "COLLABORATRICE"
    }
    
    private var roleBadgeColor: Color {
        if authManager.user?.isSuperadmin == true { return .orange }
        return salonManager.isOwner ? .purple : .blue
    }
    
    var body: some View {
        Form {
            // MARK: - Profilo Utente
            if let user = authManager.user {
                Section {
                    HStack(spacing: 16) {
                        ZStack {
                            Circle()
                                .fill(LinearGradient(
                                    colors: [Color.accentColor, Color.purple],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ))
                                .frame(width: 52, height: 52)
                            
                            Text(userInitials(user: user))
                                .font(.title3)
                                .fontWeight(.bold)
                                .foregroundStyle(.white)
                        }
                        
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(user.firstName) \(user.lastName)")
                                .font(.headline)
                            
                            Text(user.email)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            
                            HStack {
                                Text(roleBadgeTitle)
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(roleBadgeColor.opacity(0.15))
                                    .foregroundStyle(roleBadgeColor)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            
            // MARK: - Canali & Prenotazioni
            Section("Canali e Clienti") {
                NavigationLink(destination: BookingSettingsView()) {
                    SettingsRow(
                        title: "Prenotazioni Online",
                        subtitle: "Link pubblico sede, slug e condivisione",
                        icon: "link.circle.fill",
                        iconColor: .purple
                    )
                }
            }
            
            // MARK: - Calendari & Sincronizzazione
            Section("Calendari e Sincronizzazione") {
                NavigationLink(destination: CalendarSyncSettingsView()) {
                    SettingsRow(
                        title: "Feed Calendario Esterno",
                        subtitle: "Apple Calendar, Google Calendar e iCal",
                        icon: "calendar.badge.clock",
                        iconColor: .blue
                    )
                }
                
                NavigationLink(destination: LocalCalendarSettingsView()) {
                    #if os(macOS)
                    SettingsRow(
                        title: "Calendario Locale Mac",
                        subtitle: "Sincronizzazione con l'app Calendario",
                        icon: "macbook",
                        iconColor: .green
                    )
                    #else
                    SettingsRow(
                        title: "Calendario Locale",
                        subtitle: "Sincronizzazione con l'app Calendario del dispositivo",
                        icon: "iphone",
                        iconColor: .green
                    )
                    #endif
                }
            }
            
            // MARK: - Sistema
            Section("Applicazione") {
                NavigationLink(destination: SystemSettingsView()) {
                    SettingsRow(
                        title: "Sistema e Manutenzione",
                        subtitle: "Svuota cache, info server e versione",
                        icon: "gearshape.2.fill",
                        iconColor: .secondary
                    )
                }
            }
            
            // MARK: - Sicurezza
            if authManager.hasBiometricHardware {
                Section {
                    Toggle(isOn: Binding(
                        get: { authManager.isBiometricsEnabled },
                        set: { newValue in
                            Task {
                                isUpdatingBiometrics = true
                                defer { isUpdatingBiometrics = false }
                                do {
                                    try await authManager.setBiometricsEnabled(newValue)
                                    Haptics.play(.success)
                                } catch AuthError.biometricsCancelled {
                                    // User cancelled biometric prompt
                                } catch {
                                    biometricErrorMessage = error.localizedDescription
                                    showingBiometricError = true
                                    Haptics.play(.error)
                                }
                            }
                        }
                    )) {
                        Label("Accesso rapido con \(authManager.biometricsName)", systemImage: authManager.biometricsIconName)
                    }
                    .disabled(isUpdatingBiometrics)
                } header: {
                    Text("Accesso e Sicurezza")
                } footer: {
                    Text("Protegge il token di sessione con \(authManager.biometricsName) nel Portachiavi del dispositivo senza salvare la tua password.")
                        .font(.caption2)
                }
            }
            
            // MARK: - Logout
            Section {
                Button(role: .destructive) {
                    showingLogoutAlert = true
                } label: {
                    HStack {
                        Spacer()
                        Label("Esci dall'Account", systemImage: "rectangle.portrait.and.arrow.right")
                            .fontWeight(.semibold)
                        Spacer()
                    }
                }
            }
        }
        .navigationTitle("Impostazioni")
        .inlineNavigationTitle()
        .alert("Conferma Logout", isPresented: $showingLogoutAlert) {
            Button("Annulla", role: .cancel) { }
            Button("Esci", role: .destructive) {
                authManager.logout()
            }
        } message: {
            Text("Vuoi davvero uscire dall'app? Dovrai effettuare nuovamente l'accesso.")
        }
        .alert("Biometria", isPresented: $showingBiometricError) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(biometricErrorMessage ?? "Impossibile aggiornare le impostazioni biometriche.")
        }
    }
    
    private func userInitials(user: User) -> String {
        let first = user.firstName.prefix(1).uppercased()
        let last = user.lastName.prefix(1).uppercased()
        return "\(first)\(last)"
    }
}

// MARK: - SettingsRow Component
private struct SettingsRow: View {
    let title: String
    let subtitle: String
    let icon: String
    let iconColor: Color
    
    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(iconColor.opacity(0.12))
                    .frame(width: 36, height: 36)
                Image(systemName: icon)
                    .font(.body)
                    .foregroundStyle(iconColor)
            }
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                    .fontWeight(.medium)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    NavigationStack {
        SettingsView()
    }
}
