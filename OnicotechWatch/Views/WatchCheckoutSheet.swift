import SwiftUI
#if canImport(WatchKit)
import WatchKit
#endif

/// Fast, wrist-friendly checkout sheet for Apple Watch:
/// confirm the expected price in 1 tap or adjust it via Digital Crown / quick +/- buttons.
struct WatchCheckoutSheet: View {
    let appointment: WatchAppointment
    @EnvironmentObject var appointmentsVM: WatchAppointmentsViewModel
    @Environment(\.dismiss) private var dismiss
    
    @AppStorage("watchLastPaymentMethod") private var storedPaymentMethod: String = WatchPaymentMethod.cash.rawValue
    
    @State private var amountEuros: Double
    @State private var selectedMethod: WatchPaymentMethod
    @State private var isSaving: Bool = false
    @State private var errorMessage: String? = nil
    @FocusState private var crownFocused: Bool
    
    private let initialEuros: Double
    
    init(appointment: WatchAppointment) {
        self.appointment = appointment
        let startingEuros = Double(appointment.priceCents ?? 0) / 100.0
        self.initialEuros = startingEuros
        self._amountEuros = State(initialValue: startingEuros)
        let savedRaw = UserDefaults.standard.string(forKey: "watchLastPaymentMethod") ?? WatchPaymentMethod.cash.rawValue
        self._selectedMethod = State(initialValue: WatchPaymentMethod(rawValue: savedRaw) ?? .cash)
    }
    
    private var roundedCents: Int {
        max(0, Int((amountEuros * 100.0).rounded()))
    }
    
    private var formattedAmount: String {
        WatchCurrencyFormatter.euros(fromCents: roundedCents)
    }
    
    private var isModified: Bool {
        abs(amountEuros - initialEuros) >= 0.01
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                // Client name
                Text(appointment.clientName)
                    .font(.caption.bold())
                    .lineLimit(1)
                    .foregroundStyle(.secondary)
                
                // Main Amount Display (tap to toggle Digital Crown adjustment without hijacking ScrollView)
                VStack(spacing: 2) {
                    Text(formattedAmount)
                        .font(.system(.title3, design: .rounded).weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                        .minimumScaleFactor(0.75)
                        .lineLimit(1)
                        .focusable(true)
                        .focused($crownFocused)
                        .digitalCrownRotation(
                            $amountEuros,
                            from: 0.0,
                            through: 500.0,
                            by: 0.5,
                            sensitivity: .low,
                            isContinuous: false,
                            isHapticFeedbackEnabled: true
                        )
                        .accessibilityLabel("Importo incasso: \(formattedAmount)")
                        .accessibilityHint("Tocca per regolare con la Digital Crown o usa i pulsanti più e meno")
                    
                    if isModified && initialEuros > 0 {
                        Button {
                            amountEuros = initialEuros
                            playClick()
                        } label: {
                            Text("Previsto \(WatchCurrencyFormatter.euros(fromDouble: initialEuros)) · Ripristina")
                                .font(.caption2)
                                .foregroundStyle(Color.accentColor)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Text(crownFocused ? "Ruota Digital Crown" : "Tocca per Crown o usa +/-")
                            .font(.caption2)
                            .foregroundStyle(crownFocused ? Color.accentColor : .secondary)
                    }
                }
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity)
                .background(crownFocused ? Color.accentColor.opacity(0.18) : Color.white.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(crownFocused ? Color.accentColor : Color.clear, lineWidth: 1.5)
                )
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .onTapGesture {
                    crownFocused.toggle()
                    playClick()
                }
                
                // Quick +/- Adjust Buttons
                HStack(spacing: 4) {
                    adjustButton(delta: -5, label: "-5")
                    adjustButton(delta: -1, label: "-1")
                    adjustButton(delta: 1, label: "+1")
                    adjustButton(delta: 5, label: "+5")
                }
                
                // Payment Method 2x2 Grid
                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 4), GridItem(.flexible(), spacing: 4)],
                    spacing: 4
                ) {
                    ForEach(WatchPaymentMethod.allCases) { method in
                        let isSelected = selectedMethod == method
                        Button {
                            selectedMethod = method
                            playClick()
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: method.iconName)
                                    .font(.caption2)
                                Text(method.shortLabel)
                                    .font(.caption2.weight(isSelected ? .bold : .medium))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(isSelected ? Color.accentColor.opacity(0.28) : Color.white.opacity(0.08))
                            .foregroundStyle(isSelected ? .white : .secondary)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(method.shortLabel)
                        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                    }
                }
                
                if let errorMessage {
                    Text(errorMessage)
                        .font(.caption2)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                }
                
                // Primary Confirm & Collect Button
                Button {
                    Task { await confirmCheckout() }
                } label: {
                    HStack(spacing: 5) {
                        if isSaving {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Image(systemName: "checkmark.circle.fill")
                            Text("Incassa \(formattedAmount)")
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                    }
                    .font(.caption.bold())
                    .frame(maxWidth: .infinity)
                }
                .tint(.green)
                .disabled(isSaving)
                .padding(.top, 2)
            }
            .padding(.horizontal, 4)
        }
        .navigationTitle("Incasso")
    }
    
    private func adjustButton(delta: Double, label: String) -> some View {
        Button {
            crownFocused = false
            amountEuros = max(0, ((amountEuros + delta) * 100.0).rounded() / 100.0)
            playClick()
        } label: {
            Text(label)
                .font(.caption2.bold())
                .monospacedDigit()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(delta > 0 ? "Aumenta di \(Int(delta)) euro" : "Riduci di \(Int(abs(delta))) euro")
    }
    
    private func playClick() {
        #if canImport(WatchKit)
        WKInterfaceDevice.current().play(.click)
        #endif
    }
    
    private func confirmCheckout() async {
        guard !isSaving else { return }
        isSaving = true
        errorMessage = nil
        storedPaymentMethod = selectedMethod.rawValue
        
        let err = await appointmentsVM.checkout(
            id: appointment.id,
            amountPaidCents: roundedCents,
            paymentMethod: selectedMethod
        )
        
        isSaving = false
        if let err {
            errorMessage = err
        } else {
            dismiss()
        }
    }
}
