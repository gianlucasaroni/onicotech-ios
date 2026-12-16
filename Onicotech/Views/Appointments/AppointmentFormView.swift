import SwiftUI
import Foundation

struct AppointmentFormView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var salonManager: SalonManager
    @EnvironmentObject var authManager: AuthenticationManager
    var viewModel: AppointmentViewModel
    
    var appointment: Appointment?
    var preselectedClientId: UUID? = nil
    var preselectedDate: Date? = nil
    var preselectedTime: Date? = nil
    var onSaved: ((Appointment) -> Void)? = nil
    
    @State private var date = Date()
    @State private var startTime = Date()
    @State private var selectedClientId: UUID?
    @State private var selectedSalonId: UUID?
    @State private var selectedStaffMemberId: UUID?
    @State private var selectedServiceIds: Set<UUID> = []
    @State private var notes = ""
    @State private var status: AppointmentStatus = .scheduled
    @State private var isSaving = false
    
    // Client Search State
    @State private var clientSearchText = ""
    @State private var showingClientPickerSheet = false
    @State private var showingInlineCreateClient = false
    @State private var inlineClientViewModel = ClientViewModel()
    
    // Non-destructive Prefill Undo State
    @State private var prefillSnapshot: PrefillSnapshot? = nil
    @State private var showPrefillBanner = false
    @State private var formLoadErrorMessage: String? = nil
    @State private var showFormLoadError = false
    @State private var saveErrorMessage: String? = nil
    @State private var showSaveError = false
    
    private struct PrefillSnapshot {
        let serviceIds: Set<UUID>
        let staffMemberId: UUID?
        let promotionId: UUID?
        let notes: String
    }
    
    // Data sources
    @State private var clients: [Client] = []
    @State private var services: [Service] = []
    @State private var promotions: [Promotion] = []
    @State private var staffMembers: [SalonMember] = []
    @State private var selectedPromotionId: UUID?
    @State private var isLoadingData = true
    
    init(
        viewModel: AppointmentViewModel,
        appointment: Appointment? = nil,
        preselectedClientId: UUID? = nil,
        preselectedDate: Date? = nil,
        preselectedTime: Date? = nil,
        onSaved: ((Appointment) -> Void)? = nil
    ) {
        self.viewModel = viewModel
        self.appointment = appointment
        self.preselectedClientId = preselectedClientId
        self.preselectedDate = preselectedDate
        self.preselectedTime = preselectedTime
        self.onSaved = onSaved
        
        let initialDate: Date
        let initialTime: Date
        if let appointment {
            initialDate = Self.dateFormatter.date(from: appointment.date) ?? preselectedDate ?? Date()
            initialTime = MinuteIntervalTimePicker.parseTimeString(appointment.startTime)
                ?? Self.timeFormatter.date(from: appointment.startTime)
                ?? MinuteIntervalTimePicker.roundedUp(Date(), minuteInterval: 5)
        } else {
            initialDate = preselectedDate ?? Date()
            initialTime = MinuteIntervalTimePicker.roundedUp(preselectedTime ?? Date(), minuteInterval: 5)
        }
        _date = State(initialValue: initialDate)
        _startTime = State(initialValue: initialTime)
    }
    
    private var isEditing: Bool { appointment != nil }
    
    private var isValid: Bool {
        selectedClientId != nil && !selectedServiceIds.isEmpty
    }
    
    private var activePractitioners: [SalonMember] {
        staffMembers.filter { $0.active && $0.isPractitioner }
    }
    
    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        return f
    }()
    
    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        return f
    }()
    
    private var displayedServices: [Service] {
        services.filter { $0.active || ($0.id != nil && selectedServiceIds.contains($0.id!)) }
    }
    
    private var reservedProductsTotal: Int {
        appointment?.productsTotal ?? 0
    }
    
    var body: some View {
        NavigationStack {
            Group {
                if isLoadingData {
                    ProgressView("Caricamento dati...")
                } else {
                    Form {
                        Section("Data e Ora") {
                            DatePicker("Data", selection: $date, displayedComponents: .date)
                            MinuteIntervalTimePicker(title: "Ora inizio", selection: $startTime, minuteInterval: 5)
                        }
                        
                        if salonManager.salons.count > 1 {
                            Section("Sede") {
                                Picker("Sede", selection: $selectedSalonId) {
                                    Text("Predefinita / Non specificata").tag(nil as UUID?)
                                    ForEach(salonManager.salons) { salon in
                                        Text(salon.name + (salon.isDefault ? " (Predefinita)" : "")).tag(salon.id as UUID?)
                                    }
                                }
                            }
                        }
                        
                        if activePractitioners.count > 1 {
                            Section("Operatrice") {
                                Picker("Assegna a", selection: $selectedStaffMemberId) {
                                    Text("Nessuna / Salone").tag(nil as UUID?)
                                    ForEach(activePractitioners) { staff in
                                        Text(staff.displayName).tag(staff.id as UUID?)
                                    }
                                }
                            }
                        }
                        
                        Section("Cliente") {
                            if clients.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Nessun cliente disponibile")
                                        .foregroundStyle(.secondary)
                                    Button {
                                        showingInlineCreateClient = true
                                    } label: {
                                        Label("Crea nuovo cliente", systemImage: "person.badge.plus")
                                            .font(.subheadline.weight(.semibold))
                                    }
                                }
                            } else if preselectedClientId != nil, let client = clients.first(where: { $0.id == preselectedClientId }) {
                                // Client is pre-selected and locked
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Label(client.fullName, systemImage: "person.fill")
                                        Spacer()
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(.green)
                                    }
                                    if let allergies = client.allergies, !allergies.isEmpty {
                                        allergyBadgeView(allergies: allergies)
                                    }
                                }
                            } else {
                                if let selectedClientId, let client = clients.first(where: { $0.id == selectedClientId }) {
                                    // Selected client card
                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack(spacing: 12) {
                                            ZStack {
                                                Circle()
                                                    .fill(Color.accentColor.opacity(0.14))
                                                    .frame(width: 36, height: 36)
                                                Text(client.initials)
                                                    .font(.caption.bold())
                                                    .foregroundStyle(Color.accentColor)
                                            }
                                            
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(client.fullName)
                                                    .font(.body.weight(.semibold))
                                                    .foregroundStyle(.primary)
                                                if let phone = client.phone, !phone.isEmpty {
                                                    Text(phone)
                                                        .font(.caption)
                                                        .foregroundStyle(.secondary)
                                                }
                                            }
                                            
                                            Spacer()
                                            
                                            Button("Cambia") {
                                                showingClientPickerSheet = true
                                            }
                                            .font(.subheadline.bold())
                                            .foregroundStyle(Color.accentColor)
                                            .buttonStyle(.borderless)
                                            
                                            Button {
                                                self.selectedClientId = nil
                                                self.clientSearchText = ""
                                                self.showPrefillBanner = false
                                                self.prefillSnapshot = nil
                                            } label: {
                                                Image(systemName: "xmark.circle.fill")
                                                    .font(.body)
                                                    .foregroundStyle(.secondary.opacity(0.7))
                                                    .frame(minWidth: 36, minHeight: 36)
                                                    .contentShape(Rectangle())
                                            }
                                            .buttonStyle(.borderless)
                                            .accessibilityLabel("Rimuovi cliente selezionato")
                                        }
                                        
                                        if let allergies = client.allergies, !allergies.isEmpty {
                                            allergyBadgeView(allergies: allergies)
                                        }
                                    }
                                    .padding(.vertical, 2)
                                } else {
                                    // Search Input row
                                    HStack(spacing: 8) {
                                        Image(systemName: "magnifyingglass")
                                            .foregroundStyle(.secondary)
                                            .font(.subheadline)
                                        
                                        TextField("Cerca cliente per nome o telefono...", text: $clientSearchText)
                                            #if os(iOS)
                                            .textInputAutocapitalization(.words)
                                            #endif
                                            .autocorrectionDisabled()
                                        
                                        if !clientSearchText.isEmpty {
                                            Button {
                                                clientSearchText = ""
                                            } label: {
                                                Image(systemName: "xmark.circle.fill")
                                                    .foregroundStyle(.secondary.opacity(0.7))
                                            }
                                            .buttonStyle(.plain)
                                            .accessibilityLabel("Cancella ricerca")
                                        }
                                    }
                                    .padding(.vertical, 2)
                                    
                                    // Filtered results dropdown
                                    if !clientSearchText.isEmpty {
                                        let matches = filteredInlineClients
                                        if matches.isEmpty {
                                            VStack(alignment: .leading, spacing: 8) {
                                                Text("Nessun cliente corrisponde a \"\(clientSearchText)\"")
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                                Button {
                                                    showingInlineCreateClient = true
                                                } label: {
                                                    Label("Crea nuovo cliente", systemImage: "person.badge.plus")
                                                        .font(.subheadline.weight(.semibold))
                                                        .foregroundStyle(Color.accentColor)
                                                }
                                                .buttonStyle(.plain)
                                            }
                                            .padding(.vertical, 2)
                                        } else {
                                            ForEach(matches.prefix(5)) { client in
                                                Button {
                                                    Haptics.play(.selection)
                                                    selectedClientId = client.id
                                                    clientSearchText = ""
                                                } label: {
                                                    HStack(spacing: 10) {
                                                        ZStack {
                                                            Circle()
                                                                .fill(Color.accentColor.opacity(0.12))
                                                                .frame(width: 30, height: 30)
                                                            Text(client.initials)
                                                                .font(.caption2.bold())
                                                                .foregroundStyle(Color.accentColor)
                                                        }
                                                        
                                                        VStack(alignment: .leading, spacing: 1) {
                                                            Text(client.fullName)
                                                                .font(.subheadline.weight(.medium))
                                                                .foregroundStyle(.primary)
                                                            if let phone = client.phone, !phone.isEmpty {
                                                                Text(phone)
                                                                    .font(.caption2)
                                                                    .foregroundStyle(.secondary)
                                                            }
                                                        }
                                                        
                                                        Spacer()
                                                        
                                                        Image(systemName: "plus.circle")
                                                            .font(.subheadline)
                                                            .foregroundStyle(Color.accentColor)
                                                    }
                                                    .contentShape(Rectangle())
                                                }
                                                .buttonStyle(.plain)
                                                .padding(.vertical, 2)
                                            }
                                            
                                            if matches.count > 5 {
                                                Button {
                                                    showingClientPickerSheet = true
                                                } label: {
                                                    HStack {
                                                        Text("Vedi tutti i \(matches.count) risultati...")
                                                            .font(.caption.bold())
                                                            .foregroundStyle(Color.accentColor)
                                                        Spacer()
                                                        Image(systemName: "chevron.right")
                                                            .font(.caption2)
                                                            .foregroundStyle(Color.accentColor)
                                                    }
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                    } else {
                                        // Browse all or create inline
                                        Button {
                                            showingClientPickerSheet = true
                                        } label: {
                                            HStack {
                                                Text("Sfoglia tutti i clienti (\(clients.count))")
                                                    .font(.subheadline)
                                                    .foregroundStyle(Color.accentColor)
                                                Spacer()
                                                Image(systemName: "chevron.right")
                                                    .font(.caption)
                                                    .foregroundStyle(.tertiary)
                                            }
                                            .padding(.vertical, 2)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                            
                            if showPrefillBanner {
                                HStack(spacing: 8) {
                                    Image(systemName: "sparkles")
                                        .font(.caption)
                                        .foregroundStyle(Color.accentColor)
                                    Text("Servizi precompilati dall'ultimo appuntamento")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Button("Annulla") {
                                        undoPrefill()
                                    }
                                    .font(.caption.bold())
                                    .foregroundStyle(Color.accentColor)
                                    .buttonStyle(.borderless)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                        
                        Section("Servizi") {
                            if services.isEmpty {
                                Text("Nessun servizio disponibile")
                                    .foregroundStyle(.secondary)
                            } else {
                                ForEach(displayedServices) { service in
                                    Button {
                                        if let id = service.id {
                                            if selectedServiceIds.contains(id) {
                                                selectedServiceIds.remove(id)
                                            } else {
                                                selectedServiceIds.insert(id)
                                            }
                                        }
                                    } label: {
                                        HStack {
                                            VStack(alignment: .leading) {
                                                Text(service.name)
                                                    .foregroundStyle(.primary)
                                                Text("\(service.formattedPrice) · \(service.formattedDuration)")
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                            Spacer()
                                            if let id = service.id, selectedServiceIds.contains(id) {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .foregroundStyle(.blue)
                                            } else {
                                                Image(systemName: "circle")
                                                    .foregroundStyle(.gray)
                                            }
                                        }
                                    }
                                }
                                
                                if !selectedServiceIds.isEmpty {
                                    let servicesTotal = services
                                        .filter { $0.id != nil && selectedServiceIds.contains($0.id!) }
                                        .reduce(0) { $0 + $1.price }
                                    let total = servicesTotal + reservedProductsTotal
                                    let totalDuration = services
                                        .filter { $0.id != nil && selectedServiceIds.contains($0.id!) }
                                        .reduce(0) { $0 + $1.duration }
                                    
                                    // Calculate Discount
                                    let discountAmount = calculateDiscount(total: total)
                                    let finalPrice = max(0, total - discountAmount)
                                    
                                    VStack(spacing: 4) {
                                        HStack {
                                            Text(reservedProductsTotal > 0 ? "Subtotale (Servizi + Prodotti):" : "Subtotale:")
                                                .foregroundStyle(.secondary)
                                            Spacer()
                                            Text(CurrencyFormatting.euros(fromCents: total))
                                                .strikethrough(discountAmount > 0)
                                                .monospacedDigit()
                                        }
                                        
                                        if discountAmount > 0 {
                                            HStack {
                                                Text("Sconto:")
                                                    .foregroundStyle(.green)
                                                Spacer()
                                                Text(CurrencyFormatting.negativeDiscount(fromCents: discountAmount))
                                                    .foregroundStyle(.green)
                                                    .monospacedDigit()
                                            }
                                        }
                                        
                                        HStack {
                                            Text("Totale:")
                                                .fontWeight(.medium)
                                            Spacer()
                                            Text("\(CurrencyFormatting.euros(fromCents: finalPrice)) · \(totalDuration) min")
                                                .fontWeight(.medium)
                                                .foregroundStyle(Color.accentColor)
                                                .monospacedDigit()
                                        }
                                    }
                                    .font(.subheadline)
                                    .padding(.top, 4)
                                }
                            }
                        }
                        
                        Section("Promozione") {
                            Picker("Applica Promozione", selection: $selectedPromotionId) {
                                Text("Nessuna").tag(Optional<UUID>.none)
                                ForEach(promotions) { promo in
                                    Text(promo.name + " (-\(Int(promo.discountPercent))%)").tag(Optional(promo.id))
                                }
                            }
                        }
                        
                        Section("Note") {
                            TextEditor(text: $notes)
                                .frame(minHeight: 60)
                        }
                        
                        if isEditing {
                            Section("Stato") {
                                Picker("Stato", selection: $status) {
                                    ForEach(AppointmentStatus.allCases, id: \.self) { s in
                                        Label(s.displayName, systemImage: s.iconName)
                                            .tag(s)
                                    }
                                }
                            }
                        }
                    }
                    .onChange(of: selectedClientId) { _, newValue in
                        onClientChange(newClientId: newValue)
                    }
                    .onChange(of: selectedSalonId) { _, newSalonId in
                        Task {
                            if let newSalonId {
                                staffMembers = (try? await APIClient.shared.getSalonStaff(salonId: newSalonId)) ?? []
                            } else {
                                staffMembers = []
                            }
                            if let staffId = selectedStaffMemberId, !staffMembers.contains(where: { $0.id == staffId }) {
                                selectedStaffMemberId = nil
                            }
                            if !isEditing {
                                assignDefaultStaffMember()
                            }
                        }
                    }
                }
            }
            .navigationTitle(isEditing ? "Modifica Appuntamento" : "Nuovo Appuntamento")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button(isEditing ? "Salva" : "Crea") {
                            Task { await save() }
                        }
                        .disabled(!isValid)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .alert("Errore", isPresented: $showSaveError) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(saveErrorMessage ?? "Si è verificato un errore durante il salvataggio.")
            }
            .alert("Errore Caricamento", isPresented: $showFormLoadError) {
                Button("Riprova") {
                    Task { await loadFormData() }
                }
                Button("OK", role: .cancel) { }
            } message: {
                Text(formLoadErrorMessage ?? "Impossibile caricare clienti e servizi.")
            }
            .task {
                await loadFormData()
            }
            .sheet(isPresented: $showingClientPickerSheet) {
                ClientPickerSheet(
                    clients: clients,
                    selectedClientId: $selectedClientId,
                    onClientCreated: { created in
                        clients.insert(created, at: 0)
                        selectedClientId = created.id
                    }
                )
            }
            .sheet(isPresented: $showingInlineCreateClient) {
                ClientFormView(viewModel: inlineClientViewModel) { created in
                    clients.insert(created, at: 0)
                    selectedClientId = created.id
                    clientSearchText = ""
                }
            }
            .interactiveDismissDisabled(isSaving)
        }
    }
    
    private func loadFormData() async {
        isLoadingData = true
        
        if salonManager.salons.isEmpty {
            await salonManager.loadSalons()
        }
        
        do {
            async let fetchClients = APIClient.shared.getClients()
            async let fetchServices = APIClient.shared.getServices()
            async let fetchPromotions = APIClient.shared.getActivePromotions()
            clients = try await fetchClients
            services = try await fetchServices
            promotions = (try? await fetchPromotions) ?? []
        } catch {
            formLoadErrorMessage = error.localizedDescription
            showFormLoadError = true
        }
        
        // Populate form if editing
        if let appointment {
            let df = Self.dateFormatter
            if let d = df.date(from: appointment.date) { date = d }
            if let t = MinuteIntervalTimePicker.parseTimeString(appointment.startTime) ?? Self.timeFormatter.date(from: appointment.startTime) {
                startTime = t
            }
            selectedClientId = appointment.clientId
            selectedSalonId = appointment.salonId
            selectedStaffMemberId = appointment.staffMemberId ?? appointment.staffMember?.id
            
            // Merge any services attached to this appointment that are missing from the fetched catalog
            if let existingServices = appointment.services {
                for existingSvc in existingServices where existingSvc.id != nil {
                    if !services.contains(where: { $0.id == existingSvc.id }) {
                        services.append(existingSvc)
                    }
                }
            }
            let svcIds = appointment.services?.compactMap(\.id) ?? appointment.serviceIds ?? []
            selectedServiceIds = Set(svcIds)
            
            // Ensure an existing (possibly expired) promotion stays visible in the picker
            if let existingPromo = appointment.promotion,
               !promotions.contains(where: { $0.id == existingPromo.id }) {
                promotions.insert(existingPromo, at: 0)
            }
            
            notes = appointment.notes ?? ""
            status = appointment.status ?? .scheduled
            selectedPromotionId = appointment.promotionId
        } else {
            if salonManager.salons.count == 1 {
                selectedSalonId = salonManager.salons.first?.id
            } else {
                selectedSalonId = salonManager.selectedSalonId ?? salonManager.defaultSalon?.id ?? salonManager.salons.first?.id
            }
            selectedStaffMemberId = nil
            // Apply preselections for new appointments
            if let preselectedClientId {
                selectedClientId = preselectedClientId
                // Auto-select client's promo (best discount if multiple)
                if let client = clients.first(where: { $0.id == preselectedClientId }) {
                    let validPromos = promotions.filter { p in
                        client.promotionIds.contains(p.id)
                    }
                    selectedPromotionId = validPromos.max(by: { $0.discountPercent < $1.discountPercent })?.id
                }
            }
            if let preselectedDate {
                date = preselectedDate
            }
            if let preselectedTime {
                startTime = MinuteIntervalTimePicker.roundedUp(preselectedTime, minuteInterval: 5)
            }
        }
        
        if let salonId = appointment?.salonId ?? selectedSalonId {
            staffMembers = (try? await APIClient.shared.getSalonStaff(salonId: salonId)) ?? []
        }
        
        // Auto-assign practitioner for new appointments
        if !isEditing {
            assignDefaultStaffMember()
        }
        
        isLoadingData = false
    }
    
    private func assignDefaultStaffMember() {
        let practitioners = activePractitioners
        
        // 1. Se c'è una sola operatrice, imposta lei come default
        if practitioners.count == 1, let single = practitioners.first {
            selectedStaffMemberId = single.id
            return
        }
        
        guard let user = authManager.user else { return }
        let currentUserId = user.id
        
        // 2. Se ci sono più operatrici: imposta di default l'utente loggato (per ID)
        if let match = practitioners.first(where: { $0.userId == currentUserId }) {
            selectedStaffMemberId = match.id
            return
        }
        
        // 3. Oppure per corrispondenza nome/cognome
        let userFullName = "\(user.firstName) \(user.lastName)".trimmingCharacters(in: .whitespaces)
        if let match = practitioners.first(where: { staff in
            let staffName = staff.displayName.trimmingCharacters(in: .whitespaces)
            return staffName.localizedCaseInsensitiveCompare(userFullName) == .orderedSame ||
                   (!user.firstName.isEmpty && staffName.localizedCaseInsensitiveContains(user.firstName))
        }) {
            selectedStaffMemberId = match.id
            return
        }
    }
    
    private var filteredInlineClients: [Client] {
        let q = clientSearchText.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        return clients.filter { client in
            client.fullName.localizedCaseInsensitiveContains(q) ||
            (client.phone?.localizedCaseInsensitiveContains(q) ?? false) ||
            (client.email?.localizedCaseInsensitiveContains(q) ?? false)
        }
    }
    
    private func allergyBadgeView(allergies: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.caption2)
                .foregroundStyle(Color.allergyAlert)
            Text("Allergie: \(allergies)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.allergyAlert)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.allergyAlert.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
    
    private func undoPrefill() {
        guard let snapshot = prefillSnapshot else { return }
        Haptics.play(.selection)
        selectedServiceIds = snapshot.serviceIds
        selectedStaffMemberId = snapshot.staffMemberId
        selectedPromotionId = snapshot.promotionId
        notes = snapshot.notes
        showPrefillBanner = false
        prefillSnapshot = nil
    }
    
    // Watch for client selection change to auto-apply promotion and non-destructively prefill from last appointment
    func onClientChange(newClientId: UUID?) {
        guard appointment == nil else { return } // Only auto-apply for new appointments
        showPrefillBanner = false
        prefillSnapshot = nil
        
        if let clientId = newClientId,
           let client = clients.first(where: { $0.id == clientId }) {
            let validPromos = promotions.filter { p in
                client.promotionIds.contains(p.id)
            }
            let bestClientPromoId = validPromos.max(by: { $0.discountPercent < $1.discountPercent })?.id
            if selectedPromotionId == nil {
                selectedPromotionId = bestClientPromoId
            }
            
            // Non-destructive prefill from last completed appointment
            Task {
                if let prefill = try? await APIClient.shared.getLastAppointmentForClient(clientId: clientId) {
                    await MainActor.run {
                        guard self.selectedClientId == clientId else { return }
                        let hadNothingSelected = selectedServiceIds.isEmpty
                        let snapshot = PrefillSnapshot(
                            serviceIds: selectedServiceIds,
                            staffMemberId: selectedStaffMemberId,
                            promotionId: selectedPromotionId,
                            notes: notes
                        )
                        var appliedSomething = false
                        
                        if hadNothingSelected && !prefill.serviceIds.isEmpty {
                            selectedServiceIds = Set(prefill.serviceIds)
                            appliedSomething = true
                        }
                        if selectedStaffMemberId == nil, let staffId = prefill.staffMemberId {
                            selectedStaffMemberId = staffId
                            appliedSomething = true
                        }
                        if selectedPromotionId == nil, let promoId = prefill.promotionId {
                            selectedPromotionId = promoId
                            appliedSomething = true
                        }
                        if notes.isEmpty, let prefillNotes = prefill.notes, !prefillNotes.isEmpty {
                            self.notes = prefillNotes
                            appliedSomething = true
                        }
                        
                        if appliedSomething {
                            self.prefillSnapshot = snapshot
                            self.showPrefillBanner = true
                        }
                    }
                }
            }
        } else {
            selectedPromotionId = nil
        }
    }
    
    private func save() async {
        guard let clientId = selectedClientId else { return }
        isSaving = true
        
        let dateStr = Self.dateFormatter.string(from: date)
        let timeStr = Self.timeFormatter.string(from: startTime)
        let serviceIdArray = Array(selectedServiceIds)
        
        let success: Bool
        if let id = appointment?.id {
            let request = UpdateAppointmentRequest(
                date: dateStr,
                startTime: timeStr,
                clientId: clientId,
                salonId: selectedSalonId,
                staffMemberId: selectedStaffMemberId,
                serviceIds: serviceIdArray,
                notes: notes.isEmpty ? nil : notes,
                promotionId: selectedPromotionId,
                status: status
            )
            if let updated = await viewModel.updateAppointmentReturning(id: id, request: request) {
                onSaved?(updated)
                success = true
            } else {
                success = false
            }
        } else {
            let request = CreateAppointmentRequest(
                date: dateStr,
                startTime: timeStr,
                clientId: clientId,
                salonId: selectedSalonId,
                staffMemberId: selectedStaffMemberId,
                serviceIds: serviceIdArray,
                notes: notes.isEmpty ? nil : notes,
                promotionId: selectedPromotionId
            )
            success = await viewModel.createAppointment(request: request)
        }
        
        isSaving = false
        if success {
            Haptics.play(.success)
            dismiss()
        } else {
            saveErrorMessage = viewModel.errorMessage ?? "Impossibile salvare le modifiche all'appuntamento."
            viewModel.showError = false
            showSaveError = true
            Haptics.play(.error)
        }
    }
    
    private func calculateDiscount(total: Int) -> Int {
        guard let promoId = selectedPromotionId,
              let promo = promotions.first(where: { $0.id == promoId }) else { return 0 }
        return Int(Double(total) * promo.discountPercent / 100.0)
    }
}

// MARK: - Searchable Client Picker Sheet
struct ClientPickerSheet: View {
    let clients: [Client]
    @Binding var selectedClientId: UUID?
    var onClientCreated: ((Client) -> Void)? = nil
    
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var showingCreateClient = false
    @State private var createClientVM = ClientViewModel()
    
    private var filteredClients: [Client] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        if query.isEmpty {
            return clients
        }
        return clients.filter { client in
            client.fullName.localizedCaseInsensitiveContains(query) ||
            (client.phone?.localizedCaseInsensitiveContains(query) ?? false) ||
            (client.email?.localizedCaseInsensitiveContains(query) ?? false)
        }
    }
    
    var body: some View {
        NavigationStack {
            List {
                if onClientCreated != nil {
                    Section {
                        Button {
                            Haptics.play(.light)
                            showingCreateClient = true
                        } label: {
                            Label("Crea nuovo cliente", systemImage: "person.badge.plus")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                }
                
                ForEach(filteredClients) { client in
                    Button {
                        Haptics.play(.selection)
                        selectedClientId = client.id
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(Color.accentColor.opacity(0.14))
                                    .frame(width: 38, height: 38)
                                Text(client.initials)
                                    .font(.caption.bold())
                                    .foregroundStyle(Color.accentColor)
                            }
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text(client.fullName)
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(.primary)
                                
                                if let phone = client.phone, !phone.isEmpty {
                                    Text(phone)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            
                            Spacer()
                            
                            if selectedClientId == client.id {
                                Image(systemName: "checkmark")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .listStyle(.plain)
            .navigationTitle("Seleziona Cliente")
            .inlineNavigationTitle()
            #if os(iOS)
            .searchable(
                text: $searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Cerca per nome, telefono o email..."
            )
            #else
            .searchable(
                text: $searchText,
                prompt: "Cerca per nome, telefono o email..."
            )
            #endif
            .overlay {
                if filteredClients.isEmpty && !clients.isEmpty {
                    ContentUnavailableView {
                        Label("Nessun cliente trovato", systemImage: "magnifyingglass")
                    } description: {
                        Text("Nessun cliente corrisponde a \"\(searchText)\"")
                    } actions: {
                        if onClientCreated != nil {
                            Button("Crea nuovo cliente") {
                                showingCreateClient = true
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Chiudi") {
                        dismiss()
                    }
                }
                if onClientCreated != nil {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            showingCreateClient = true
                        } label: {
                            Image(systemName: "person.badge.plus")
                        }
                        .accessibilityLabel("Crea nuovo cliente")
                    }
                }
            }
            .sheet(isPresented: $showingCreateClient) {
                ClientFormView(viewModel: createClientVM) { created in
                    onClientCreated?(created)
                    selectedClientId = created.id
                    dismiss()
                }
            }
        }
    }
}
    

