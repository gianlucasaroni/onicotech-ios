import SwiftUI

struct SystemSettingsView: View {
    @ObservedObject private var watchConnectivity = WatchConnectivityManager.shared
    @State private var isLoading = false
    @State private var showingCacheAlert = false
    @State private var cacheAlertMessage = ""
    
    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }
    
    private var appBuild: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }
    
    var body: some View {
        Form {
            Section {
                Button {
                    Task { await invalidateCache() }
                } label: {
                    HStack {
                        Label("Svuota Cache Locale", systemImage: "trash")
                            .foregroundStyle(.red)
                        Spacer()
                        if isLoading {
                            ProgressView()
                        }
                    }
                }
                .disabled(isLoading)
            } header: {
                Text("Memoria e Dati")
            } footer: {
                Text("Rimuove i dati temporanei scaricati dall'applicazione per forzare un ricaricamento completo dal server.")
                    .font(.caption2)
            }
            
            Section("Connessione Server") {
                HStack {
                    Text("API Server")
                    Spacer()
                    Text(APIClient.baseServerURL)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                
                HStack {
                    Text("Portale Web")
                    Spacer()
                    Text(APIClient.baseWebURL)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            
            #if os(iOS)
            Section("Apple Watch") {
                HStack {
                    Label("Stato Apple Watch", systemImage: "applewatch")
                    Spacer()
                    if watchConnectivity.isWatchAppInstalled {
                        Text("App Installata")
                            .font(.caption)
                            .foregroundStyle(.green)
                    } else if watchConnectivity.isWatchPaired {
                        Text("Abbinato")
                            .font(.caption)
                            .foregroundStyle(.blue)
                    } else {
                        Text("Non rilevato")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                
                HStack {
                    Label("Raggiungibilità", systemImage: "dot.radiowaves.left.and.right")
                    Spacer()
                    Text(watchConnectivity.isReachable ? "Connesso" : "In background")
                        .font(.caption)
                        .foregroundStyle(watchConnectivity.isReachable ? .green : .secondary)
                }
                
                if let lastSync = watchConnectivity.lastSyncStatus {
                    HStack {
                        Text("Ultimo invio")
                        Spacer()
                        Text(lastSync)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.trailing)
                    }
                }
                
                Button {
                    watchConnectivity.syncState()
                    Haptics.play(.success)
                } label: {
                    Label("Sincronizza con Apple Watch", systemImage: "arrow.triangle.2.circlepath")
                        .foregroundStyle(Color.accentColor)
                }
            }
            #endif
            
            Section("Informazioni Applicazione") {
                HStack {
                    Text("Nome App")
                    Spacer()
                    Text("Onicotech")
                        .foregroundStyle(.secondary)
                }
                
                HStack {
                    Text("Versione")
                    Spacer()
                    Text(appVersion)
                        .foregroundStyle(.secondary)
                }
                
                HStack {
                    Text("Build")
                    Spacer()
                    Text(appBuild)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Sistema")
        .inlineNavigationTitle()
        .alert("Cache", isPresented: $showingCacheAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(cacheAlertMessage)
        }
    }
    
    private func invalidateCache() async {
        isLoading = true
        do {
            try await APIClient.shared.invalidateCache()
            cacheAlertMessage = "La cache locale è stata svuotata con successo."
        } catch {
            cacheAlertMessage = "Errore durante lo svuotamento della cache: \(error.localizedDescription)"
        }
        isLoading = false
        showingCacheAlert = true
    }
}
