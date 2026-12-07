import SwiftUI

struct ProductFormView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var salonManager: SalonManager
    @ObservedObject var viewModel: ProductViewModel
    
    var productToEdit: Product?
    
    @State private var name: String = ""
    @State private var brand: String = ""
    @State private var category: String = productCategories.first ?? "Oli Cuticole"
    @State private var barcode: String = ""
    @State private var priceEurosText: String = "12.00"
    @State private var costEurosText: String = "5.00"
    @State private var minStockAlertText: String = "3"
    @State private var showInOnlineBooking: Bool = false
    @State private var initialStockMap: [UUID: String] = [:]
    @State private var isSubmitting = false
    
    var isEditing: Bool {
        productToEdit != nil
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Dati Prodotto") {
                    TextField("Nome Prodotto (es. Olio Cuticole Mandorla)", text: $name)
                    TextField("Brand / Marchio (opzionale)", text: $brand)
                    
                    Picker("Categoria", selection: $category) {
                        ForEach(productCategories, id: \.self) { cat in
                            Text(cat).tag(cat)
                        }
                    }
                    
                    TextField("Codice a Barre / SKU", text: $barcode)
                }
                
                Section("Prezzi & Margini (€)") {
                    HStack {
                        Text("Prezzo Vendita al Pubblico")
                        Spacer()
                        TextField("0.00", text: $priceEurosText)
                            .decimalKeyboard()
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                        Text("€")
                            .foregroundStyle(.secondary)
                    }
                    
                    HStack {
                        Text("Costo Acquisto Fornitore")
                        Spacer()
                        TextField("0.00", text: $costEurosText)
                            .decimalKeyboard()
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                        Text("€")
                            .foregroundStyle(.secondary)
                    }
                    
                    if let priceCents = CurrencyFormatting.cents(from: priceEurosText),
                       let costCents = CurrencyFormatting.cents(from: costEurosText),
                       priceCents > 0 {
                        let marginCents = priceCents - costCents
                        let marginPercent = (Double(marginCents) / Double(priceCents)) * 100.0
                        HStack {
                            Text("Margine Stimato")
                            Spacer()
                            Text("\(marginCents >= 0 ? "+" : "")\(CurrencyFormatting.euros(fromCents: marginCents)) (\(String(format: "%.0f%%", marginPercent)))")
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(marginPercent > 40 ? .green : .blue)
                        }
                    }
                }
                
                Section("Scorte & Avvisi") {
                    HStack {
                        Text("Soglia Minima Avviso Sottoscorta")
                        Spacer()
                        TextField("3", text: $minStockAlertText)
                            .numberKeyboard()
                            .multilineTextAlignment(.trailing)
                            .frame(width: 60)
                        Text("pz")
                            .foregroundStyle(.secondary)
                    }
                    Text("Quando la scorta del salone scende a o sotto questo valore, apparirà un avviso arancione.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                
                Section("Prenotazione Online & Cross-Selling") {
                    Toggle("Consiglia nella Prenotazione Online", isOn: $showInOnlineBooking)
                    Text("Se attivo, il prodotto verrà proposto alle clienti per la cura a casa subito dopo aver scelto il trattamento online.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                
                if !isEditing && !salonManager.salons.isEmpty {
                    Section("Giacenze Iniziali per Sede") {
                        ForEach(salonManager.salons) { salon in
                            HStack {
                                Text(salon.name)
                                Spacer()
                                TextField("0", text: Binding(
                                    get: { initialStockMap[salon.id] ?? "0" },
                                    set: { initialStockMap[salon.id] = $0 }
                                ))
                                .numberKeyboard()
                                .multilineTextAlignment(.trailing)
                                .frame(width: 60)
                                Text("pz")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle(isEditing ? "Modifica Prodotto" : "Nuovo Prodotto")
            .inlineNavigationTitle()
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") {
                        Task {
                            await submitForm()
                        }
                    }
                    .disabled(isSubmitting || name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let p = productToEdit {
                    name = p.name
                    brand = p.brand ?? ""
                    category = p.category
                    barcode = p.barcode ?? ""
                    priceEurosText = CurrencyFormatting.editableInput(fromCents: p.price)
                    costEurosText = CurrencyFormatting.editableInput(fromCents: p.cost)
                    minStockAlertText = "\(p.minStockAlert)"
                    showInOnlineBooking = p.showInOnlineBooking ?? false
                } else {
                    for salon in salonManager.salons {
                        initialStockMap[salon.id] = "0"
                    }
                }
            }
            .alert("Errore", isPresented: $viewModel.showError) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(viewModel.errorMessage ?? "Impossibile salvare il prodotto.")
            }
            .interactiveDismissDisabled(isSubmitting)
        }
    }
    
    private func submitForm() async {
        isSubmitting = true
        
        let priceCents = max(0, CurrencyFormatting.cents(from: priceEurosText) ?? 0)
        let costCents = max(0, CurrencyFormatting.cents(from: costEurosText) ?? 0)
        let minAlert = max(0, Int(minStockAlertText) ?? 3)
        
        if let p = productToEdit {
            let req = UpdateProductRequest(
                name: name.trimmingCharacters(in: .whitespaces),
                brand: brand.isEmpty ? nil : brand,
                category: category,
                barcode: barcode.isEmpty ? nil : barcode,
                price: priceCents,
                cost: costCents,
                minStockAlert: minAlert,
                showInOnlineBooking: showInOnlineBooking,
                active: p.active
            )
            let success = await viewModel.updateProduct(id: p.id, req)
            isSubmitting = false
            if success {
                Haptics.play(.success)
                dismiss()
            }
        } else {
            var stocks: [String: Int] = [:]
            for (salonId, qtyStr) in initialStockMap {
                if let q = Int(qtyStr), q > 0 {
                    stocks[salonId.uuidString] = q
                }
            }
            
            let req = CreateProductRequest(
                name: name.trimmingCharacters(in: .whitespaces),
                brand: brand.isEmpty ? nil : brand,
                category: category,
                barcode: barcode.isEmpty ? nil : barcode,
                price: priceCents,
                cost: costCents,
                minStockAlert: minAlert,
                active: true,
                showInOnlineBooking: showInOnlineBooking,
                initialStocks: stocks.isEmpty ? nil : stocks
            )
            
            let success = await viewModel.createProduct(req, salonId: salonManager.selectedSalonId)
            isSubmitting = false
            if success {
                Haptics.play(.success)
                dismiss()
            }
        }
    }
}
