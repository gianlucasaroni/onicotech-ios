import SwiftUI
import Observation

enum AppTab: Hashable {
    case home
    case appointments
    case clients
    case management
    // Direct sidebar tabs for iPadOS / macOS TabSection
    case salons
    case services
    case products
    case promotions
    case expenses
    case statistics
    case taxes
    case settings
}

enum ManagementDestination: Hashable {
    case salons
    case services
    case products
    case promotions
    case expenses
    case statistics
    case taxes
    case settings
    case bookingSettings
    case calendarSyncSettings
}

enum GlobalSheet: Identifiable {
    case newAppointment(date: Date?, time: Date?, clientId: UUID?)
    case newClient
    case newSale
    case newProduct
    case newExpense
    
    var id: String {
        switch self {
        case .newAppointment(let d, let t, let c):
            return "newAppointment-\(d?.timeIntervalSince1970 ?? 0)-\(t?.timeIntervalSince1970 ?? 0)-\(c?.uuidString ?? "")"
        case .newClient: return "newClient"
        case .newSale: return "newSale"
        case .newProduct: return "newProduct"
        case .newExpense: return "newExpense"
        }
    }
}

@MainActor
@Observable
final class NavigationRouter {
    var selectedTab: AppTab = .home
    var isSidebarLayout: Bool = false
    var managementPath = NavigationPath()
    var activeSheet: GlobalSheet? = nil
    
    // Deep-link / filter intents consumed by destination views
    var pendingAppointmentDate: Date? = nil
    var pendingAppointmentStatusFilter: AppointmentStatus? = nil
    var pendingClientSearch: String? = nil
    var pendingProductSearch: String? = nil
    var pendingExpenseSearch: String? = nil
    var pendingPromotionSearch: String? = nil
    
    // Global keyboard command ticks (⌘R, ⌘T)
    var refreshTick: Int = 0
    var goToTodayTick: Int = 0
    
    // MARK: - Quick Actions (Global Sheets)
    
    func openNewAppointment(date: Date? = nil, time: Date? = nil, clientId: UUID? = nil) {
        activeSheet = .newAppointment(date: date, time: time, clientId: clientId)
    }
    
    func openNewClient() {
        activeSheet = .newClient
    }
    
    func openNewSale() {
        activeSheet = .newSale
    }
    
    func openNewProduct() {
        activeSheet = .newProduct
    }
    
    func openNewExpense() {
        activeSheet = .newExpense
    }
    
    // MARK: - Navigation Intents
    
    func navigateToAppointments(date: Date? = nil, statusFilter: AppointmentStatus? = nil) {
        if let date {
            pendingAppointmentDate = date
        }
        pendingAppointmentStatusFilter = statusFilter
        selectedTab = .appointments
    }
    
    func navigateToClients(search: String? = nil) {
        if let search, !search.isEmpty {
            pendingClientSearch = search
        }
        selectedTab = .clients
    }
    
    func navigateToManagement(_ destination: ManagementDestination) {
        if isSidebarLayout {
            switch destination {
            case .salons: selectedTab = .salons
            case .services: selectedTab = .services
            case .products: selectedTab = .products
            case .promotions: selectedTab = .promotions
            case .expenses: selectedTab = .expenses
            case .statistics: selectedTab = .statistics
            case .taxes: selectedTab = .taxes
            case .settings, .bookingSettings, .calendarSyncSettings:
                selectedTab = .settings
            }
        } else {
            selectedTab = .management
            managementPath = NavigationPath()
            managementPath.append(destination)
        }
    }
    
    func triggerRefresh() {
        refreshTick &+= 1
    }
    
    func triggerGoToToday() {
        selectedTab = .appointments
        goToTodayTick &+= 1
    }
    
    func reset() {
        selectedTab = .home
        managementPath = NavigationPath()
        activeSheet = nil
        pendingAppointmentDate = nil
        pendingAppointmentStatusFilter = nil
        pendingClientSearch = nil
        pendingProductSearch = nil
        pendingExpenseSearch = nil
        pendingPromotionSearch = nil
    }
}

// MARK: - Environment Registration

struct NavigationRouterKey: EnvironmentKey {
    static let defaultValue: NavigationRouter? = nil
}

extension EnvironmentValues {
    var navigationRouter: NavigationRouter? {
        get { self[NavigationRouterKey.self] }
        set { self[NavigationRouterKey.self] = newValue }
    }
}

// MARK: - Reusable Command Palette Toolbar Trigger

struct CommandPaletteToolbarButton: View {
    @Environment(\.commandPaletteState) private var commandPaletteState
    
    var body: some View {
        Button {
            Haptics.play(.light)
            commandPaletteState?.open()
        } label: {
            Image(systemName: "magnifyingglass")
        }
        .accessibilityLabel("Ricerca rapida e comandi")
        .accessibilityHint("Apre la palette di ricerca e azioni rapide")
    }
}
