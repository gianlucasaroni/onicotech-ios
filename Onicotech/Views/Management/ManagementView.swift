import SwiftUI

struct ManagementView: View {
    @EnvironmentObject var salonManager: SalonManager
    @EnvironmentObject var authManager: AuthenticationManager
    @Bindable var router: NavigationRouter
    
    @MainActor
    init(router: NavigationRouter? = nil) {
        self.router = router ?? NavigationRouter()
    }
    
    private var isOwner: Bool {
        salonManager.isOwner || (authManager.user?.isSuperadmin == true)
    }
    
    var body: some View {
        NavigationStack(path: $router.managementPath) {
            List {
                Section("Attività") {
                    NavigationLink(value: ManagementDestination.salons) {
                        Label("Sedi e Saloni", systemImage: "building.2.fill")
                    }
                    
                    NavigationLink(value: ManagementDestination.services) {
                        Label("Servizi", systemImage: "scissors")
                    }
                    
                    NavigationLink(value: ManagementDestination.products) {
                        Label("Prodotti & Magazzino", systemImage: "shippingbox.fill")
                    }
                    
                    NavigationLink(value: ManagementDestination.promotions) {
                        Label("Promozioni", systemImage: "tag.fill")
                    }
                    
                    if isOwner {
                        NavigationLink(value: ManagementDestination.expenses) {
                            Label("Spese", systemImage: "creditcard.fill")
                        }
                        
                        NavigationLink(value: ManagementDestination.statistics) {
                            Label("Statistiche & Incassi", systemImage: "chart.xyaxis.line")
                        }
                        
                        NavigationLink(value: ManagementDestination.taxes) {
                            Label("Calcolatore Fiscale", systemImage: "percent")
                        }
                    }
                }
                
                Section("Account") {
                    NavigationLink(value: ManagementDestination.settings) {
                        Label("Impostazioni", systemImage: "gear")
                    }
                }
            }
            .navigationTitle("Gestione")
            .toolbar {
                ToolbarItem(placement: .automatic) {
                    CommandPaletteToolbarButton()
                }
            }
            .navigationDestination(for: ManagementDestination.self) { destination in
                switch destination {
                case .salons:
                    SalonListView()
                case .services:
                    ServiceListView()
                case .products:
                    ProductListView()
                case .promotions:
                    PromotionListView()
                case .expenses:
                    ExpenseListView()
                case .statistics:
                    StatisticsView()
                case .taxes:
                    TaxCalculatorView()
                case .settings:
                    SettingsView()
                case .bookingSettings:
                    BookingSettingsView()
                case .calendarSyncSettings:
                    CalendarSyncSettingsView()
                }
            }
        }
    }
}

#Preview {
    ManagementView()
}
