import SwiftUI

struct ActiveAppointmentCard<Destination: View>: View {
    let appointment: WatchAppointment
    var onComplete: () -> Void
    var onOpenTimer: () -> Void
    let detailDestination: () -> Destination
    
    @State private var showingCompleteConfirm = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            NavigationLink(destination: detailDestination) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 8, height: 8)
                        Text("IN CORSO")
                            .font(.caption2.bold())
                            .foregroundStyle(.green)
                        
                        Spacer()
                        
                        Text(appointment.timeRangeFormatted)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    
                    Text(appointment.clientName)
                        .font(.headline)
                        .fontWeight(.bold)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    
                    Text(appointment.serviceName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    
                    if appointment.hasAllergies, let allergies = appointment.allergies {
                        HStack(spacing: 4) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption2)
                            Text(allergies)
                                .font(.caption2.bold())
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.red.opacity(0.2))
                        .foregroundStyle(.red)
                        .clipShape(Capsule())
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Tocca per aprire il dettaglio dell'appuntamento")
            
            HStack(spacing: 8) {
                Button {
                    showingCompleteConfirm = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark")
                        Text("Fine")
                    }
                    .font(.caption.bold())
                }
                .tint(.green)
                .accessibilityLabel("Completa trattamento di \(appointment.clientName)")
                
                Button(action: onOpenTimer) {
                    HStack(spacing: 4) {
                        Image(systemName: "timer")
                        Text("Timer")
                    }
                    .font(.caption.bold())
                }
                .tint(Color.accentColor)
                .accessibilityLabel("Apri timer lampada UV")
            }
            .padding(.top, 2)
        }
        .padding(10)
        .background(Color.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 14))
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
