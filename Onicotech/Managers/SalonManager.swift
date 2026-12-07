import Foundation
import SwiftUI
import Combine

@MainActor
final class SalonManager: ObservableObject {
    @Published var salons: [Salon] = []
    @Published var memberships: [SalonMember] = []
    @Published var selectedSalon: Salon? = nil
    @Published var activeRole: String = ""
    @Published var authUserRole: String? = nil
    @Published var isLoading = false
    @Published var errorMessage: String? = nil
    
    private let userDefaultsKey = "selectedSalonId"
    
    /// Fail-closed ownership check: true only when active salon role is "owner" or user is platform "superadmin".
    var isOwner: Bool {
        activeRole == "owner" || authUserRole == "superadmin"
    }
    
    var selectedSalonId: UUID? {
        selectedSalon?.id
    }
    
    var hasMultipleSalons: Bool {
        salons.count > 1
    }
    
    var canSelectAllSalons: Bool {
        isOwner && hasMultipleSalons
    }
    
    var defaultSalon: Salon? {
        salons.first(where: { $0.isDefault }) ?? salons.first
    }
    
    init() {
        // Hydrate initial role from JWT claims if a token already exists (fail-closed to "")
        hydrateRoleFromJWT()
    }
    
    func clear() {
        salons = []
        memberships = []
        selectedSalon = nil
        activeRole = ""
        authUserRole = nil
        errorMessage = nil
    }
    
    func updateAuthUserRole(_ role: String?) {
        authUserRole = role
    }
    
    func selectSalon(_ salon: Salon?) {
        if salon == nil && !canSelectAllSalons {
            return
        }
        
        selectedSalon = salon
        if let id = salon?.id {
            UserDefaults.standard.set(id.uuidString, forKey: userDefaultsKey)
        } else {
            UserDefaults.standard.set("all", forKey: userDefaultsKey)
        }
        
        updateActiveRole()
        
        if let salon {
            Task {
                await performSwitchSalon(salon)
            }
        } else {
            WatchConnectivityManager.shared.syncState(salon: nil, clearSalon: true)
        }
    }
    
    func loadSalons(authUserRole: String? = nil) async {
        if let authUserRole {
            self.authUserRole = authUserRole
        } else if self.authUserRole == nil {
            hydrateRoleFromJWT()
        }
        
        isLoading = true
        errorMessage = nil
        do {
            let loadedMemberships = try await APIClient.shared.getUserSalons()
            self.memberships = loadedMemberships
            
            var salonsById: [UUID: Salon] = [:]
            for membership in loadedMemberships {
                if let embeddedSalon = membership.salon {
                    salonsById[embeddedSalon.id] = embeddedSalon
                } else {
                    salonsById[membership.salonId] = Salon(
                        id: membership.salonId,
                        name: membership.salonName ?? "Salone",
                        slug: nil,
                        address: nil,
                        city: nil,
                        postalCode: nil,
                        phone: nil,
                        email: nil,
                        notes: nil,
                        isDefault: false,
                        active: membership.active,
                        createdAt: nil,
                        updatedAt: nil
                    )
                }
            }
            
            let hasOwnerMembership = loadedMemberships.contains { $0.role == "owner" }
            if hasOwnerMembership || self.authUserRole == "superadmin" || loadedMemberships.isEmpty {
                if let ownedSalons = try? await APIClient.shared.getSalons() {
                    for salon in ownedSalons {
                        salonsById[salon.id] = salon
                    }
                }
            }
            
            self.salons = salonsById.values.sorted { lhs, rhs in
                if lhs.isDefault != rhs.isDefault { return lhs.isDefault }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
            
            self.restoreSelection()
            self.updateActiveRole()
            
            // Staff or single-salon users cannot remain in "all" mode
            if self.selectedSalon == nil && !self.canSelectAllSalons, let fallback = self.defaultSalon {
                self.selectedSalon = fallback
                UserDefaults.standard.set(fallback.id.uuidString, forKey: userDefaultsKey)
                self.updateActiveRole()
            }
            
            // Align JWT activeSalonId with selected salon when needed
            if let selected = self.selectedSalon {
                let jwtSalonId = (TokenStorage.jwtPayload()?["activeSalonId"] as? String).flatMap(UUID.init(uuidString:))
                if jwtSalonId != selected.id {
                    await performSwitchSalon(selected)
                } else {
                    WatchConnectivityManager.shared.syncState(salon: selected)
                }
            } else {
                WatchConnectivityManager.shared.syncState(salon: nil, clearSalon: true)
            }
            
            self.isLoading = false
        } catch {
            self.errorMessage = error.localizedDescription
            self.isLoading = false
        }
    }
    
    private func performSwitchSalon(_ salon: Salon) async {
        do {
            let switched = try await APIClient.shared.switchSalon(salonId: salon.id)
            TokenStorage.accessToken = switched.token
            self.activeRole = switched.role
            WatchConnectivityManager.shared.syncState(token: switched.token, salon: salon)
        } catch {
            // Keep UI responsive; sync current salon state to Watch anyway
            WatchConnectivityManager.shared.syncState(salon: salon)
            print("[SalonManager] switchSalon error: \(error.localizedDescription)")
        }
    }
    
    private func hydrateRoleFromJWT() {
        guard let payload = TokenStorage.jwtPayload() else { return }
        if let isSuperadmin = payload["isSuperadmin"] as? Bool, isSuperadmin {
            self.authUserRole = "superadmin"
        } else if let userRole = payload["userRole"] as? String {
            self.authUserRole = userRole
        }
        if let jwtRole = payload["role"] as? String, !jwtRole.isEmpty {
            self.activeRole = jwtRole
        }
    }
    
    private func updateActiveRole() {
        if let selected = selectedSalon {
            if let membership = memberships.first(where: { $0.salonId == selected.id }) {
                activeRole = membership.role
                return
            }
        } else if memberships.contains(where: { $0.role == "owner" }) {
            // "All Salons" view is only valid for owners
            activeRole = "owner"
            return
        }
        
        if authUserRole == "superadmin" {
            activeRole = "owner"
            return
        }
        
        if let jwtRole = TokenStorage.jwtPayload()?["role"] as? String, !jwtRole.isEmpty {
            activeRole = jwtRole
        } else {
            activeRole = ""
        }
    }
    
    private func restoreSelection() {
        guard !salons.isEmpty else {
            selectedSalon = nil
            return
        }
        
        let saved = UserDefaults.standard.string(forKey: userDefaultsKey)
        if saved == "all" {
            selectedSalon = nil
            return
        }
        
        if let saved, let uuid = UUID(uuidString: saved), let found = salons.first(where: { $0.id == uuid }) {
            selectedSalon = found
            return
        }
        
        // If single salon, auto-select it. Otherwise if there is a default salon, default to it.
        if salons.count == 1 {
            selectedSalon = salons.first
        } else if let def = salons.first(where: { $0.isDefault }) {
            selectedSalon = def
        } else {
            selectedSalon = nil // Tutte le sedi
        }
        
        if let id = selectedSalon?.id {
            UserDefaults.standard.set(id.uuidString, forKey: userDefaultsKey)
        } else {
            UserDefaults.standard.set("all", forKey: userDefaultsKey)
        }
    }
}
