import SwiftUI

struct ServiceFormView: View {
    @Environment(\.dismiss) private var dismiss
    var viewModel: ServiceViewModel
    
    var service: Service?
    
    @State private var name = ""
    @State private var description = ""
    @State private var priceText = ""
    @State private var durationText = ""
    @State private var showInOnlineBooking = true
    @State private var active = true
    @State private var isSaving = false
    
    private var isEditing: Bool { service != nil }
    
    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (CurrencyFormatting.cents(from: priceText) ?? 0) > 0 &&
        (Int(durationText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0) > 0
    }
    
    var body: some View {
        @Bindable var viewModel = viewModel
        NavigationStack {
            Form {
                Section("Dettagli") {
                    TextField("Nome servizio *", text: $name)
                    TextField("Descrizione", text: $description)
                }
                
                Section("Prezzo e Durata") {
                    HStack {
                        Text("€")
                        TextField("Prezzo *", text: $priceText)
                            .decimalKeyboard()
                    }
                    HStack {
                        TextField("Durata (min)", text: $durationText)
                            .numberKeyboard()
                        Text("minuti")
                            .foregroundStyle(.secondary)
                    }
                }
                
                Section("Prenotazione Online") {
                    Toggle("Visibile nella Prenotazione Online", isOn: $showInOnlineBooking)
                    Text("Se attivo, le clienti potranno selezionare questo trattamento dalla pagina web di prenotazione.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                
                if isEditing {
                    Section {
                        Toggle("Attivo", isOn: $active)
                    }
                }
            }
            .navigationTitle(isEditing ? "Modifica Servizio" : "Nuovo Servizio")
            .inlineNavigationTitle()
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEditing ? "Salva" : "Crea") {
                        Task { await save() }
                    }
                    .disabled(!isValid || isSaving)
                }
            }
            .onAppear {
                if let service {
                    name = service.name
                    description = service.description ?? ""
                    priceText = CurrencyFormatting.editableInput(fromCents: service.price)
                    durationText = "\(service.duration)"
                    showInOnlineBooking = service.showInOnlineBooking ?? true
                    active = service.active
                }
            }
            .alert("Errore", isPresented: $viewModel.showError) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(viewModel.errorMessage ?? "Impossibile salvare il servizio.")
            }
            .interactiveDismissDisabled(isSaving)
        }
    }
    
    private func save() async {
        guard let priceCents = CurrencyFormatting.cents(from: priceText),
              priceCents > 0,
              let duration = Int(durationText.trimmingCharacters(in: .whitespacesAndNewlines)),
              duration > 0 else { return }
        
        isSaving = true
        
        var newService = Service(
            id: service?.id, // Preserve ID for update
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            description: description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : description.trimmingCharacters(in: .whitespacesAndNewlines),
            price: priceCents,
            duration: duration,
            active: active,
            showInOnlineBooking: showInOnlineBooking
        )
        
        let success: Bool
        if let id = service?.id {
            success = await viewModel.updateService(id: id, newService)
        } else {
            // ID is nil for create, backend assigns it
            newService.id = nil 
            success = await viewModel.createService(newService)
        }
        
        isSaving = false
        if success {
            Haptics.play(.success)
            dismiss()
        }
    }
}
