import SwiftUI

/// Highlighted card for the current/next open appointment with 1-tap checkout access.
struct ActiveAppointmentCard<Destination: View>: View {
    let appointment: WatchAppointment
    var onCheckout: () -> Void
    let detailDestination: () -> Destination
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            NavigationLink(destination: detailDestination) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("PROSSIMO")
                            .font(.caption2.bold())
                            .foregroundStyle(Color.accentColor)
                        
                        Spacer()
                        
                        Text(appointment.timeRangeFormatted)
                            .font(.caption2.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    
                    Text(appointment.clientName)
                        .font(.headline)
                        .fontWeight(.bold)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    
                    HStack(spacing: 4) {
                        Text(appointment.serviceName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        
                        if let price = appointment.formattedPrice {
                            Spacer(minLength: 2)
                            Text(price)
                                .font(.caption2.bold())
                                .monospacedDigit()
                                .foregroundStyle(.green)
                        }
                    }
                    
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
            
            Button(action: onCheckout) {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                    Text("Completa e Incassa")
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .font(.caption.bold())
                .frame(maxWidth: .infinity)
            }
            .tint(.green)
            .padding(.top, 2)
            .accessibilityLabel("Completa e incassa appuntamento di \(appointment.clientName)")
        }
        .padding(10)
        .background(Color.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}
