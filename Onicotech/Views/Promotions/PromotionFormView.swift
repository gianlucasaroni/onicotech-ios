import SwiftUI

struct PromotionFormView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var salonManager: SalonManager
    @ObservedObject var viewModel: PromotionViewModel
    var promotionToEdit: Promotion?
    
    @State private var name = ""
    @State private var description = ""
    @State private var selectedSalonId: UUID?
    @State private var discountPercent: Double = 10
    @State private var active = true
    @State private var hasStartDate = false
    @State private var startDate = Date()
    @State private var hasEndDate = false
    @State private var endDate = Date().addingTimeInterval(86400 * 30) // +30 days
    @State private var isSaving = false
    
    // Client selection
    @State private var clientViewModel = ClientViewModel()
    @State private var selectedClients: Set<UUID> = []
    
    var isEditing: Bool { promotionToEdit != nil }
    
    private var hasDateRangeError: Bool {
        hasStartDate && hasEndDate && Calendar.current.startOfDay(for: endDate) < Calendar.current.startOfDay(for: startDate)
    }
    
    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        discountPercent >= 1 &&
        !hasDateRangeError
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Dettagli") {
                    TextField("Nome Promozione *", text: $name)
                    TextField("Descrizione (opzionale)", text: $description)
                    
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Sconto")
                            Spacer()
                            Text("\(Int(discountPercent))%")
                                .font(.headline)
                                .foregroundStyle(Color.accentColor)
                                .monospacedDigit()
                        }
                        Slider(value: $discountPercent, in: 1...100, step: 1)
                            .accessibilityLabel("Percentuale di sconto")
                            .accessibilityValue("\(Int(discountPercent)) percento")
                    }
                    
                    Toggle("Attiva", isOn: $active)
                }
                
                if !salonManager.salons.isEmpty {
                    Section("Sede") {
                        Picker("Sede", selection: $selectedSalonId) {
                            Text("Tutte le Sedi / Globale").tag(nil as UUID?)
                            ForEach(salonManager.salons) { salon in
                                Text(salon.name + (salon.isDefault ? " (Predefinita)" : "")).tag(salon.id as UUID?)
                            }
                        }
                    }
                }
                
                Section("Validità") {
                    Toggle("Data Inizio", isOn: $hasStartDate)
                    if hasStartDate {
                        DatePicker("Inizio", selection: $startDate, displayedComponents: [.date])
                    }
                    
                    Toggle("Data Fine", isOn: $hasEndDate)
                    if hasEndDate {
                        DatePicker("Fine", selection: $endDate, displayedComponents: [.date])
                    }
                    
                    if hasDateRangeError {
                        Label("La data di fine deve essere uguale o successiva alla data di inizio.", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
                
                Section("Applica alle Clienti (\(selectedClients.count))") {
                    if clientViewModel.isLoading && clientViewModel.clients.isEmpty {
                        ProgressView()
                    } else if clientViewModel.clients.isEmpty {
                        Text("Nessuna cliente disponibile")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(clientViewModel.clients) { client in
                            if let clientId = client.id {
                                Button {
                                    Haptics.play(.selection)
                                    if selectedClients.contains(clientId) {
                                        selectedClients.remove(clientId)
                                    } else {
                                        selectedClients.insert(clientId)
                                    }
                                } label: {
                                    HStack {
                                        Text(client.fullName)
                                            .foregroundStyle(.primary)
                                        Spacer()
                                        Image(systemName: selectedClients.contains(clientId) ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(selectedClients.contains(clientId) ? Color.accentColor : .secondary)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .navigationTitle(isEditing ? "Modifica Promozione" : "Nuova Promozione")
            .inlineNavigationTitle()
            .scrollDismissesKeyboard(.interactively)
            .task {
                await clientViewModel.loadClients()
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                        .disabled(isSaving)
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
            .alert("Errore", isPresented: $viewModel.showError) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(viewModel.errorMessage ?? "Impossibile salvare la promozione.")
            }
            .onAppear {
                if let promo = promotionToEdit {
                    name = promo.name
                    description = promo.description ?? ""
                    discountPercent = max(1, min(100, promo.discountPercent))
                    active = promo.active
                    if let start = promo.startDate {
                        hasStartDate = true
                        startDate = start
                    }
                    if let end = promo.endDate {
                        hasEndDate = true
                        endDate = end
                    }
                    if let clients = promo.clientIds {
                        selectedClients = Set(clients)
                    }
                    selectedSalonId = promo.salonId
                } else {
                    selectedSalonId = salonManager.selectedSalonId ?? salonManager.defaultSalon?.id
                }
            }
            .interactiveDismissDisabled(isSaving)
        }
    }
    
    private func save() async {
        guard isValid, !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedDesc = description.trimmingCharacters(in: .whitespacesAndNewlines)
        
        let newPromo = Promotion(
            id: promotionToEdit?.id ?? UUID(),
            userId: UUID(), // Backend overrides with authenticated user
            salonId: selectedSalonId,
            name: trimmedName,
            description: trimmedDesc.isEmpty ? nil : trimmedDesc,
            discountPercent: max(1, min(100, discountPercent)),
            startDate: hasStartDate ? startDate : nil,
            endDate: hasEndDate ? endDate : nil,
            active: active,
            clientIds: Array(selectedClients),
            createdAt: Date(),
            updatedAt: Date()
        )
        
        let success: Bool
        if isEditing {
            success = await viewModel.updatePromotion(id: newPromo.id, newPromo)
        } else {
            success = await viewModel.createPromotion(newPromo)
        }
        
        if success {
            Haptics.play(.success)
            dismiss()
        }
    }
}
