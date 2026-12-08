//
//  OnicotechApp.swift
//  Onicotech
//
//  Created by Gianluca Saroni on 10/02/26.
//

import SwiftUI

@main
struct OnicotechApp: App {
    @StateObject private var authManager = AuthenticationManager()
    @StateObject private var salonManager = SalonManager()
    @State private var router = NavigationRouter()
    @State private var commandPaletteState = CommandPaletteState()
    @Environment(\.scenePhase) private var scenePhase
    
    init() {
        KingfisherConfigurator.configure()
        #if os(iOS)
        // Activate WCSession immediately on launch (including background WatchConnectivity wakeups)
        _ = WatchConnectivityManager.shared
        #endif
    }
    
    var body: some Scene {
        WindowGroup {
            ContentView(router: router, commandPaletteState: commandPaletteState)
                .environmentObject(authManager)
                .environmentObject(salonManager)
                #if os(iOS)
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active && authManager.isAuthenticated {
                        WatchConnectivityManager.shared.syncState()
                    }
                }
                #endif
                #if os(macOS)
                .frame(minWidth: 900, minHeight: 620)
                #endif
        }
        #if os(macOS)
        .defaultSize(width: 1180, height: 780)
        #endif
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Nuovo Appuntamento") {
                    router.openNewAppointment()
                }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(!authManager.isAuthenticated)
                
                Button("Nuova Cliente") {
                    router.openNewClient()
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(!authManager.isAuthenticated)
                
                Button("Nuova Vendita al Banco") {
                    router.openNewSale()
                }
                .keyboardShortcut("v", modifiers: [.command, .shift])
                .disabled(!authManager.isAuthenticated)
                
                Button("Nuovo Prodotto") {
                    router.openNewProduct()
                }
                .disabled(!authManager.isAuthenticated)
                
                if salonManager.isOwner || authManager.user?.isSuperadmin == true {
                    Button("Nuova Spesa") {
                        router.openNewExpense()
                    }
                    .disabled(!authManager.isAuthenticated)
                }
            }
            
            CommandMenu("Navigazione") {
                Button("Ricerca Rapida e Comandi") {
                    commandPaletteState.toggle()
                }
                .keyboardShortcut("k", modifiers: .command)
                .disabled(!authManager.isAuthenticated)
                
                Divider()
                
                Button("Aggiorna") {
                    router.triggerRefresh()
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(!authManager.isAuthenticated)
                
                Button("Vai a Oggi") {
                    router.triggerGoToToday()
                }
                .keyboardShortcut("t", modifiers: .command)
                .disabled(!authManager.isAuthenticated)
            }
        }
    }
}
