import SwiftUI
internal import EventKit

struct ContentView: View {
    @EnvironmentObject var authManager: AuthenticationManager
    @EnvironmentObject var salonManager: SalonManager
    @Bindable var router: NavigationRouter
    @Bindable var commandPaletteState: CommandPaletteState
    
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif
    
    // Shared view models for global creation sheets
    @State private var globalAppointmentVM = AppointmentViewModel()
    @State private var globalClientVM = ClientViewModel()
    @StateObject private var globalProductVM = ProductViewModel()
    
    @MainActor
    init(
        router: NavigationRouter? = nil,
        commandPaletteState: CommandPaletteState? = nil
    ) {
        self.router = router ?? NavigationRouter()
        self.commandPaletteState = commandPaletteState ?? CommandPaletteState()
    }
    
    private var isOwner: Bool {
        salonManager.isOwner || (authManager.user?.isSuperadmin == true)
    }
    
    private var usesSidebarLayout: Bool {
        #if os(macOS)
        return true
        #else
        return horizontalSizeClass == .regular
        #endif
    }
    
    var body: some View {
        Group {
            if authManager.isAuthenticated {
                authenticatedRoot
                    .task {
                        await salonManager.loadSalons(authUserRole: authManager.user?.role)
                        router.isSidebarLayout = usesSidebarLayout
                        configureGlobalCommandPalette()
                    }
                    .onChange(of: usesSidebarLayout) { _, newValue in
                        router.isSidebarLayout = newValue
                        if newValue && router.selectedTab == .management {
                            router.selectedTab = .home
                        } else if !newValue && isSidebarOnlyTab(router.selectedTab) {
                            router.selectedTab = .management
                        }
                    }
                    .environment(\.navigationRouter, router)
                    .environment(\.commandPaletteState, commandPaletteState)
                    .sheet(item: $router.activeSheet, onDismiss: {
                        router.triggerRefresh()
                    }) { sheet in
                        globalSheetContent(for: sheet)
                    }
                    .overlay(alignment: .center) {
                        CommandPaletteView(state: commandPaletteState)
                    }
            } else {
                LoginView()
            }
        }
        .onChange(of: authManager.user?.role) { _, newRole in
            salonManager.updateAuthUserRole(newRole)
        }
        .onChange(of: authManager.isAuthenticated) { _, isAuth in
            if !isAuth {
                salonManager.clear()
                router.reset()
                commandPaletteState.close()
            }
        }
    }
    
    @ViewBuilder
    private var authenticatedRoot: some View {
        if usesSidebarLayout {
            TabView(selection: $router.selectedTab) {
                Tab("Home", systemImage: "house", value: AppTab.home) {
                    NavigationStack {
                        DashboardView()
                    }
                }
                
                Tab("Appuntamenti", systemImage: "calendar", value: AppTab.appointments) {
                    NavigationStack {
                        AppointmentListView()
                    }
                }
                
                Tab("Clienti", systemImage: "person.2", value: AppTab.clients) {
                    NavigationStack {
                        ClientListView()
                    }
                }
                
                TabSection("Gestione") {
                    Tab("Sedi e Saloni", systemImage: "building.2.fill", value: AppTab.salons) {
                        NavigationStack {
                            SalonListView()
                        }
                    }
                    
                    Tab("Servizi", systemImage: "scissors", value: AppTab.services) {
                        NavigationStack {
                            ServiceListView()
                        }
                    }
                    
                    Tab("Prodotti", systemImage: "shippingbox.fill", value: AppTab.products) {
                        NavigationStack {
                            ProductListView()
                        }
                    }
                    
                    Tab("Promozioni", systemImage: "tag.fill", value: AppTab.promotions) {
                        NavigationStack {
                            PromotionListView()
                        }
                    }
                    
                    if isOwner {
                        Tab("Spese", systemImage: "creditcard.fill", value: AppTab.expenses) {
                            NavigationStack {
                                ExpenseListView()
                            }
                        }
                        
                        Tab("Statistiche", systemImage: "chart.xyaxis.line", value: AppTab.statistics) {
                            NavigationStack {
                                StatisticsView()
                            }
                        }
                        
                        Tab("Calcolatore Fiscale", systemImage: "percent", value: AppTab.taxes) {
                            NavigationStack {
                                TaxCalculatorView()
                            }
                        }
                    }
                }
                
                TabSection("Account") {
                    Tab("Impostazioni", systemImage: "gear", value: AppTab.settings) {
                        NavigationStack {
                            SettingsView()
                        }
                    }
                }
            }
            .tabViewStyle(.sidebarAdaptable)
        } else {
            TabView(selection: $router.selectedTab) {
                Tab("Home", systemImage: "house", value: AppTab.home) {
                    NavigationStack {
                        DashboardView()
                    }
                }
                
                Tab("Appuntamenti", systemImage: "calendar", value: AppTab.appointments) {
                    NavigationStack {
                        AppointmentListView()
                    }
                }
                
                Tab("Clienti", systemImage: "person.2", value: AppTab.clients) {
                    NavigationStack {
                        ClientListView()
                    }
                }
                
                Tab("Gestione", systemImage: "square.grid.2x2", value: AppTab.management) {
                    ManagementView(router: router)
                }
            }
            .tabViewStyle(.sidebarAdaptable)
        }
    }
    
    @ViewBuilder
    private func globalSheetContent(for sheet: GlobalSheet) -> some View {
        switch sheet {
        case .newAppointment(let date, let time, let clientId):
            AppointmentFormView(
                viewModel: globalAppointmentVM,
                preselectedClientId: clientId,
                preselectedDate: date,
                preselectedTime: time
            )
        case .newClient:
            ClientFormView(viewModel: globalClientVM)
        case .newSale:
            ProductSaleFormView(
                viewModel: globalProductVM,
                defaultSalonId: salonManager.selectedSalonId
            )
            .task {
                if globalProductVM.products.isEmpty {
                    await globalProductVM.loadProducts(salonId: salonManager.selectedSalonId)
                }
            }
        case .newProduct:
            ProductFormView(viewModel: globalProductVM)
        case .newExpense:
            ExpenseFormView(expense: nil, onSave: {
                router.triggerRefresh()
            })
        }
    }
    
    private func isSidebarOnlyTab(_ tab: AppTab) -> Bool {
        switch tab {
        case .home, .appointments, .clients, .management:
            return false
        case .salons, .services, .products, .promotions, .expenses, .statistics, .taxes, .settings:
            return true
        }
    }
    
    private func configureGlobalCommandPalette() {
        commandPaletteState.setSalonManager(salonManager)
        
        // Quick Actions (always wired regardless of active tab)
        commandPaletteState.onNewAppointment = { [weak router] in
            router?.openNewAppointment()
        }
        commandPaletteState.onNewClient = { [weak router] in
            router?.openNewClient()
        }
        commandPaletteState.onNewSale = { [weak router] in
            router?.openNewSale()
        }
        commandPaletteState.onNewProduct = { [weak router] in
            router?.openNewProduct()
        }
        commandPaletteState.onNewExpense = { [weak router] in
            router?.openNewExpense()
        }
        
        // Navigation Actions (deep-link into destination tabs & views)
        commandPaletteState.onNavigateAppointments = { [weak router] _, dateStr in
            let parsed = dateStr.flatMap { DateFormatting.isoDateFormatter.date(from: $0) }
            router?.navigateToAppointments(date: parsed)
        }
        commandPaletteState.onNavigateClients = { [weak router] search, _ in
            router?.navigateToClients(search: search)
        }
        commandPaletteState.onNavigateServices = { [weak router] in
            router?.navigateToManagement(.services)
        }
        commandPaletteState.onNavigateProducts = { [weak router] newSale, newProduct, search in
            if newSale {
                router?.openNewSale()
            } else if newProduct {
                router?.openNewProduct()
            } else {
                router?.pendingProductSearch = search
                router?.navigateToManagement(.products)
            }
        }
        commandPaletteState.onNavigateExpenses = { [weak router] newExpense, search in
            if newExpense {
                router?.openNewExpense()
            } else {
                router?.pendingExpenseSearch = search
                router?.navigateToManagement(.expenses)
            }
        }
        commandPaletteState.onNavigateStatistics = { [weak router] in
            router?.navigateToManagement(.statistics)
        }
        commandPaletteState.onNavigateTaxes = { [weak router] in
            router?.navigateToManagement(.taxes)
        }
        commandPaletteState.onNavigatePromotions = { [weak router] search in
            router?.pendingPromotionSearch = search
            router?.navigateToManagement(.promotions)
        }
        commandPaletteState.onNavigateSettings = { [weak router] section in
            switch section {
            case .hours, .staff:
                router?.navigateToManagement(.salons)
            case .booking:
                router?.navigateToManagement(.bookingSettings)
            case .system:
                router?.navigateToManagement(.settings)
            }
        }
    }
}

// Environment key for command palette
struct CommandPaletteStateKey: EnvironmentKey {
    static let defaultValue: CommandPaletteState? = nil
}

extension EnvironmentValues {
    var commandPaletteState: CommandPaletteState? {
        get { self[CommandPaletteStateKey.self] }
        set { self[CommandPaletteStateKey.self] = newValue }
    }
}

#Preview {
    ContentView()
}

extension View {
    @ViewBuilder
    func inlineNavigationTitle() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    @ViewBuilder
    func decimalKeyboard() -> some View {
        #if os(iOS)
        self.keyboardType(.decimalPad)
        #else
        self
        #endif
    }

    @ViewBuilder
    func numberKeyboard() -> some View {
        #if os(iOS)
        self.keyboardType(.numberPad)
        #else
        self
        #endif
    }

    @ViewBuilder
    func phoneKeyboard() -> some View {
        #if os(iOS)
        self.keyboardType(.phonePad)
        #else
        self
        #endif
    }
    
    @ViewBuilder
    func emailKeyboard() -> some View {
        #if os(iOS)
        self.keyboardType(.emailAddress)
            .textInputAutocapitalization(.never)
        #else
        self
        #endif
    }
}
