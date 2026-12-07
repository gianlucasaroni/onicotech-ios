import SwiftUI

struct WatchAppointmentDetailView: View {
    let appointmentId: UUID
    let initialAppointment: WatchAppointment
    var onComplete: () -> Void
    var onOpenTimer: () -> Void
    
    @EnvironmentObject var appointmentsVM: WatchAppointmentsViewModel
    @State private var showingCompleteConfirm = false
    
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
                
                // Allergies Alert (unified semantic red across Watch & iOS)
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
                
                // Actions
                if !appointment.isCompleted && !appointment.isCancelled {
                    VStack(spacing: 6) {
                        Button {
                            showingCompleteConfirm = true
                        } label: {
                            HStack {
                                Image(systemName: "checkmark.circle.fill")
                                Text("Segna Completato")
                            }
                            .font(.caption.bold())
                            .frame(maxWidth: .infinity)
                        }
                        .tint(.green)
                        
                        Button(action: onOpenTimer) {
                            HStack {
                                Image(systemName: "timer")
                                Text("Avvia Timer Lampada")
                            }
                            .font(.caption.bold())
                            .frame(maxWidth: .infinity)
                        }
                        .tint(Color.accentColor)
                    }
                    .padding(.top, 4)
                }
            }
            .padding(.horizontal)
        }
        .navigationTitle("Dettaglio")
        .confirmationDialog(
            "Completare il trattamento?",
            isPresented: $showingCompleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Segna Completato") {
                onComplete()
            }
            Button("Annulla", role: .cancel) { }
        } message: {
            Text("Vuoi segnare come completato l'appuntamento di \(appointment.clientName)?")
        }
    }
}
