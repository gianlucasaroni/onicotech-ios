import SwiftUI

struct AppointmentCheckoutSheet: View {
    let appointment: Appointment
    var viewModel: AppointmentViewModel
    var onCompleted: ((Appointment) -> Void)? = nil
    
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var salonManager: SalonManager
    
    @State private var paymentMethod: CheckoutPaymentMethod = .cash
    @State private var cashReceivedText: String = ""
    @State private var notes: String = ""
    @State private var extraCartItems: [CartItem] = []
    @State private var availableProducts: [Product] = []
    @State private var showingProductPicker = false
    @State private var isSubmitting = false
    @State private var completedAppointment: Appointment? = nil
    @State private var localErrorMessage: String? = nil
    @State private var showLocalError = false
    
    private var activeSalonId: UUID? {
        appointment.salonId ?? salonManager.selectedSalonId ?? salonManager.defaultSalon?.id
    }
    
    private var baseAppointmentTotalCents: Int {
        appointment.calculatedGrandTotal
    }
    
    private var extraProductsTotalCents: Int {
        extraCartItems.reduce(0) { $0 + $1.subtotal }
    }
    
    private var grandTotalCents: Int {
        baseAppointmentTotalCents + extraProductsTotalCents
    }
    
    private var cashReceivedCents: Int? {
        CurrencyFormatting.cents(from: cashReceivedText)
    }
    
    private var changeDueCents: Int? {
        guard paymentMethod == .cash, let received = cashReceivedCents else { return nil }
        return received - grandTotalCents
    }
    
    var body: some View {
        NavigationStack {
            Group {
                if let finished = completedAppointment {
                    checkoutSuccessView(for: finished)
                } else {
                    checkoutFormView
                }
            }
            .navigationTitle(completedAppointment == nil ? "Checkout & Incasso" : "Incasso Registrato")
            .inlineNavigationTitle()
            .toolbar {
                if completedAppointment == nil {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Annulla") { dismiss() }
                            .disabled(isSubmitting)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        if isSubmitting {
                            ProgressView()
                        } else {
                            Button("Conferma") {
                                Task { await submitCheckout() }
                            }
                            .fontWeight(.semibold)
                        }
                    }
                } else {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Fine") { dismiss() }
                            .fontWeight(.semibold)
                    }
                }
            }
            .sheet(isPresented: $showingProductPicker) {
                if let salonId = activeSalonId {
                    ProductCatalogPickerView(
                        products: availableProducts.filter { $0.active && $0.stock(for: salonId) > 0 },
                        salonId: salonId
                    ) { product in
                        addExtraProduct(product)
                    }
                }
            }
            .alert("Errore", isPresented: $showLocalError) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(localErrorMessage ?? "Impossibile completare il checkout.")
            }
            .interactiveDismissDisabled(isSubmitting)
            .task {
                notes = appointment.notes ?? ""
                if let salonId = activeSalonId {
                    availableProducts = (try? await APIClient.shared.getProducts(salonId: salonId)) ?? []
                }
            }
        }
    }
    
    // MARK: - Checkout Form
    
    private var checkoutFormView: some View {
        Form {
            // Client & Appointment Header
            Section("Riepilogo Appuntamento") {
                HStack {
                    Label(appointment.client?.fullName ?? "Cliente", systemImage: "person.fill")
                        .font(.headline)
                    Spacer()
                    Text("\(DateFormatting.italianDate(from: appointment.date)) · \(appointment.startTime)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                
                if let services = appointment.services, !services.isEmpty {
                    ForEach(services) { service in
                        HStack {
                            Text(service.name)
                                .font(.subheadline)
                            Spacer()
                            Text(service.formattedPrice)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }
                
                if let reserved = appointment.products, !reserved.isEmpty {
                    ForEach(reserved) { item in
                        HStack {
                            Text("\(item.quantity)x \(item.displayName)")
                                .font(.subheadline)
                            Spacer()
                            Text(item.formattedSubtotal)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }
                
                if let discount = appointment.discountAmount, discount > 0 {
                    HStack {
                        Text(appointment.promotion.map { "Sconto (\($0.name))" } ?? "Sconto")
                            .font(.subheadline)
                            .foregroundStyle(.green)
                        Spacer()
                        Text(appointment.formattedDiscountAmount)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.green)
                            .monospacedDigit()
                    }
                }
            }
            
            // Upsell Extra Retail Products
            Section {
                ForEach($extraCartItems) { $item in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(item.product.name)
                                .font(.subheadline.weight(.medium))
                            Spacer()
                            Text(CurrencyFormatting.euros(fromCents: item.subtotal))
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                        }
                        HStack {
                            Text("\(CurrencyFormatting.euros(fromCents: item.unitPrice)) cad.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Stepper(value: $item.quantity, in: 1...99) {
                                Text("\(item.quantity) pz")
                                    .font(.caption.monospacedDigit())
                            }
                            .fixedSize()
                        }
                    }
                    .padding(.vertical, 2)
                }
                .onDelete { offsets in
                    extraCartItems.remove(atOffsets: offsets)
                }
                
                if activeSalonId != nil {
                    Button {
                        Haptics.play(.light)
                        showingProductPicker = true
                    } label: {
                        Label("Aggiungi Prodotto Retail", systemImage: "bag.badge.plus")
                    }
                }
            } header: {
                Text("Prodotti Extra (Upsell)")
            } footer: {
                if !extraCartItems.isEmpty {
                    Text("Scorri verso sinistra per rimuovere un prodotto aggiunto.")
                }
            }
            
            // Payment Method Picker
            Section("Metodo di Pagamento") {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(CheckoutPaymentMethod.allCases) { method in
                        let isSelected = paymentMethod == method
                        Button {
                            Haptics.play(.selection)
                            paymentMethod = method
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: method.iconName)
                                    .font(.subheadline)
                                Text(method.displayName)
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .padding(.horizontal, 8)
                            .background(isSelected ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.08))
                            .foregroundStyle(isSelected ? Color.accentColor : .primary)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                    }
                }
                .padding(.vertical, 4)
            }
            
            // Cash Received & Automatic Change Calculator
            if paymentMethod == .cash {
                Section("Contanti & Calcolo Resto") {
                    HStack {
                        Text("Importo Ricevuto")
                        Spacer()
                        TextField("0,00", text: $cashReceivedText)
                            .decimalKeyboard()
                            .multilineTextAlignment(.trailing)
                            .frame(width: 100)
                        Text("€")
                            .foregroundStyle(.secondary)
                    }
                    
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            quickCashButton(label: "Esatto", cents: grandTotalCents)
                            ForEach([2000, 5000, 10000], id: \.self) { presetCents in
                                if presetCents >= grandTotalCents {
                                    quickCashButton(label: CurrencyFormatting.wholeEuros(fromCents: presetCents), cents: presetCents)
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    
                    if let diff = changeDueCents {
                        HStack {
                            Text(diff >= 0 ? "Resto da consegnare" : "Importo mancante")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(CurrencyFormatting.euros(fromCents: abs(diff)))
                                .font(.headline.weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(diff >= 0 ? .green : .red)
                        }
                    }
                }
            }
            
            // Notes
            Section("Note di Chiusura (opzionale)") {
                TextField("Note su trattamento o incasso...", text: $notes, axis: .vertical)
                    .lineLimit(2...4)
            }
            
            // Grand Total Summary
            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Totale da Incassare")
                            .font(.headline)
                        Text(paymentMethod.displayName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(CurrencyFormatting.euros(fromCents: grandTotalCents))
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Color.accentColor)
                        .monospacedDigit()
                }
                .padding(.vertical, 4)
                
                Button {
                    Task { await submitCheckout() }
                } label: {
                    HStack {
                        Spacer()
                        if isSubmitting {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Label("Completa e Incassa \(CurrencyFormatting.euros(fromCents: grandTotalCents))", systemImage: "checkmark.seal.fill")
                                .font(.headline)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 8)
                    .foregroundStyle(.white)
                    .background(Color.ctaGreen)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(isSubmitting)
            }
        }
        .scrollDismissesKeyboard(.interactively)
    }
    
    // MARK: - Post-Checkout Success & WhatsApp Receipt
    
    private func checkoutSuccessView(for finished: Appointment) -> some View {
        VStack(spacing: 20) {
            Spacer()
            
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 56))
                .foregroundStyle(.green)
                .accessibilityHidden(true)
            
            VStack(spacing: 6) {
                Text("Appuntamento Completato!")
                    .font(.title2.weight(.bold))
                Text("\(CurrencyFormatting.euros(fromCents: finished.calculatedGrandTotal)) · \(paymentMethod.displayName)")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            
            if let change = changeDueCents, change > 0 {
                Text("Resto consegnato: \(CurrencyFormatting.euros(fromCents: change))")
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.green.opacity(0.12))
                    .foregroundStyle(.green)
                    .clipShape(Capsule())
            }
            
            if let receiptURL = whatsappReceiptURL(for: finished) {
                Link(destination: receiptURL) {
                    Label("Invia Riepilogo su WhatsApp", systemImage: "message.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color.ctaGreen)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.horizontal)
            }
            
            Button {
                dismiss()
            } label: {
                Text("Torna all'Agenda")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color.secondary.opacity(0.14))
                    .foregroundStyle(.primary)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.horizontal)
            
            Spacer()
        }
        .padding()
    }
    
    // MARK: - Helpers
    
    private func quickCashButton(label: String, cents: Int) -> some View {
        Button {
            Haptics.play(.selection)
            cashReceivedText = CurrencyFormatting.editableInput(fromCents: cents)
        } label: {
            Text(label)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(minHeight: 36)
                .background(Color.accentColor.opacity(0.12))
                .foregroundStyle(Color.accentColor)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
    
    private func addExtraProduct(_ product: Product) {
        if let idx = extraCartItems.firstIndex(where: { $0.product.id == product.id }) {
            extraCartItems[idx].quantity += 1
        } else {
            extraCartItems.append(CartItem(product: product, quantity: 1, unitPrice: product.price))
        }
    }
    
    private func submitCheckout() async {
        guard let appointmentId = appointment.id else { return }
        isSubmitting = true
        defer { isSubmitting = false }
        
        let extraRequests: [CheckoutProductItemRequest]? = extraCartItems.isEmpty
            ? nil
            : extraCartItems.map {
                CheckoutProductItemRequest(
                    productId: $0.product.id,
                    quantity: $0.quantity,
                    unitPrice: $0.unitPrice
                )
            }
        
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let request = CheckoutAppointmentRequest(
            paymentMethod: paymentMethod.rawValue,
            amountPaid: grandTotalCents,
            notes: trimmedNotes.isEmpty ? nil : trimmedNotes,
            promotionId: appointment.promotionId,
            products: extraRequests
        )
        
        if let updated = await viewModel.checkoutAppointment(id: appointmentId, request: request) {
            Haptics.play(.success)
            onCompleted?(updated)
            completedAppointment = updated
        } else {
            localErrorMessage = viewModel.errorMessage ?? "Impossibile registrare il checkout."
            showLocalError = true
            Haptics.play(.error)
        }
    }
    
    private func whatsappReceiptURL(for finished: Appointment) -> URL? {
        guard let client = finished.client ?? appointment.client,
              let phone = client.phone, !phone.isEmpty,
              client.isPhoneMasked != true else {
            return nil
        }
        let salonName = finished.salon?.name ?? appointment.salon?.name ?? salonManager.selectedSalon?.name ?? "Onicotech"
        var msg = "Ciao \(client.firstName)! ✨ Grazie per essere stata da \(salonName)!\n\n"
        msg += "📅 \(DateFormatting.italianDate(from: finished.date)) ore \(finished.startTime)\n"
        if let services = finished.services ?? appointment.services, !services.isEmpty {
            msg += "💅 Trattamenti: \(services.map(\.name).joined(separator: ", "))\n"
        }
        if !extraCartItems.isEmpty {
            let itemsStr = extraCartItems.map { "\($0.quantity)x \($0.product.name)" }.joined(separator: ", ")
            msg += "🛍️ Prodotti: \(itemsStr)\n"
        }
        msg += "💳 Totale: \(CurrencyFormatting.euros(fromCents: finished.calculatedGrandTotal)) (\(paymentMethod.displayName))\n"
        msg += "\nA presto! 💅✨"
        return ContactURLHelper.whatsappURL(phone: phone, message: msg)
    }
}
