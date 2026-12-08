import SwiftUI

struct WatchAppointmentDetailView: View {
    let appointmentId: UUID
    let initialAppointment: WatchAppointment
    
    @EnvironmentObject var appointmentsVM: WatchAppointmentsViewModel
    @State private var showingCheckout = false
    
    private var appointment: WatchAppointment {
        appointmentsVM.appointments.first(where: { $0.id == appointmentId }) ?? initialAppointment
    }
    
    private var statusText: String {
        if appointment.isCompleted { return "Completato" }
        if appointment.isCancelled { return "Annullato" }
        if appointment.isPending { return "In Attesa" }
        return "Confermato"
    }
    
    private var statusColor: Color {
        if appointment.isCompleted { return .green }
        if appointment.isCancelled { return .red }
        if appointment.isPending { return .orange }
        return .blue
    }
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                // Header
                VStack(alignment: .leading, spacing: 2) {
                    Text(appointment.clientName)
                        .font(.headline)
                        .fontWeight(.bold)
                    
                    Text(appointment.serviceName)
                        .font(.caption)
                        .foregroundStyle(Color.accentColor)
                }
                
                Divider()
                
                // Time & Status
                HStack {
                    Label(appointment.timeRangeFormatted, systemImage: "clock")
                        .font(.caption2)
                    
                    Spacer()
                    
                    Text(statusText)
                        .font(.caption2.bold())
                        .foregroundStyle(statusColor)
                }
                
                // Price & Payment Summary
                if let price = appointment.formattedPrice {
                    HStack {
                        Label(appointment.isCompleted ? "Incassato" : "Prezzo", systemImage: "eurosign.circle")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        
                        Spacer()
                        
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(price)
                                .font(.caption2.bold())
                                .monospacedDigit()
                                .foregroundStyle(appointment.isCompleted ? .green : .primary)
                            if let paymentLabel = appointment.paymentMethodDisplay {
                                Text(paymentLabel)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                
                // Allergies Alert
                if appointment.hasAllergies, let allergies = appointment.allergies {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 4) {
                            Image(systemName: "exclamationmark.triangle.fill")
                            Text("ATTENZIONE ALLERGIE")
                        }
                        .font(.caption2.bold())
                        .foregroundStyle(.red)
                        
                        Text(allergies)
                            .font(.caption2)
                            .foregroundStyle(.white)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.red.opacity(0.18))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                
                // Notes
                if let notes = appointment.notes, !notes.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("NOTE")
                            .font(.caption2.bold())
                            .foregroundStyle(.secondary)
                        Text(notes)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                
                // Primary Action: Complete & Collect Payment
                if !appointment.isCompleted && !appointment.isCancelled {
                    Button {
                        showingCheckout = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "checkmark.circle.fill")
                            Text("Completa e Incassa")
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .font(.caption.bold())
                        .frame(maxWidth: .infinity)
                    }
                    .tint(.green)
                    .padding(.top, 4)
                }
            }
            .padding(.horizontal)
        }
        .navigationTitle("Dettaglio")
        .sheet(isPresented: $showingCheckout) {
            NavigationStack {
                WatchCheckoutSheet(appointment: appointment)
            }
        }
    }
}
