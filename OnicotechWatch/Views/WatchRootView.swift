import SwiftUI

struct WatchRootView: View {
    @EnvironmentObject var sessionManager: WatchSessionManager
    @EnvironmentObject var appointmentsVM: WatchAppointmentsViewModel
    @State private var selectedTab: Int = 0
    
    var body: some View {
        if !sessionManager.isAuthenticated {
            UnauthenticatedWatchView()
        } else {
            TabView(selection: $selectedTab) {
                // Tab 1: Today's Appointments & Active Treatment
                NavigationStack {
                    ScrollView {
                        VStack(spacing: 10) {
                            // Salon & Progress Header
                            HStack {
                                Image(systemName: "building.2.fill")
                                    .font(.caption2)
                                    .foregroundStyle(Color.accentColor)
                                    .accessibilityHidden(true)
                                
                                Text(sessionManager.salonName ?? "Salone")
                                    .font(.caption2.bold())
                                    .lineLimit(1)
                                
                                Spacer()
                                
                                if appointmentsVM.totalCount > 0 {
                                    Text("\(appointmentsVM.completedCount)/\(appointmentsVM.totalCount)")
                                        .font(.caption2.bold())
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.horizontal, 4)
                            
                            // Error banner with retry
                            if let errorMessage = appointmentsVM.errorMessage {
                                VStack(spacing: 6) {
                                    HStack(spacing: 4) {
                                        Image(systemName: "exclamationmark.triangle.fill")
                                            .font(.caption2)
                                            .foregroundStyle(.orange)
                                        Text(errorMessage)
                                            .font(.caption2)
                                            .foregroundStyle(.primary)
                                            .multilineTextAlignment(.leading)
                                    }
                                    Button("Riprova") {
                                        Task {
                                            await appointmentsVM.loadAppointments()
                                        }
                                    }
                                    .font(.caption2.bold())
                                    .tint(Color.accentColor)
                                }
                                .padding(8)
                                .frame(maxWidth: .infinity)
                                .background(Color.orange.opacity(0.15))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                            
                            // Active Treatment Card (tappable to detail + confirmation before complete)
                            if let active = appointmentsVM.activeAppointment {
                                ActiveAppointmentCard(
                                    appointment: active,
                                    onComplete: {
                                        appointmentsVM.markCompleted(id: active.id)
                                    },
                                    onOpenTimer: {
                                        selectedTab = 1
                                    },
                                    detailDestination: {
                                        WatchAppointmentDetailView(
                                            appointmentId: active.id,
                                            initialAppointment: active,
                                            onComplete: {
                                                appointmentsVM.markCompleted(id: active.id)
                                            },
                                            onOpenTimer: {
                                                selectedTab = 1
                                            }
                                        )
                                    }
                                )
                            }
                            
                            // Next Client Card (wrapped in NavigationLink to detail)
                            if let next = appointmentsVM.nextAppointment {
                                NavigationLink(destination: WatchAppointmentDetailView(
                                    appointmentId: next.id,
                                    initialAppointment: next,
                                    onComplete: {
                                        appointmentsVM.markCompleted(id: next.id)
                                    },
                                    onOpenTimer: {
                                        selectedTab = 1
                                    }
                                )) {
                                    NextAppointmentCard(appointment: next)
                                }
                                .buttonStyle(.plain)
                            }
                            
                            // Full Agenda List
                            if appointmentsVM.appointments.isEmpty && !appointmentsVM.isLoading {
                                VStack(spacing: 4) {
                                    Image(systemName: "calendar.badge.checkmark")
                                        .font(.title3)
                                        .foregroundStyle(.secondary)
                                    Text("Nessun appuntamento oggi")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.vertical, 16)
                            } else {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("AGENDA OGGI")
                                        .font(.caption2.bold())
                                        .foregroundStyle(.secondary)
                                        .padding(.leading, 4)
                                    
                                    ForEach(appointmentsVM.appointments) { apt in
                                        NavigationLink(destination: WatchAppointmentDetailView(
                                            appointmentId: apt.id,
                                            initialAppointment: apt,
                                            onComplete: {
                                                appointmentsVM.markCompleted(id: apt.id)
                                            },
                                            onOpenTimer: {
                                                selectedTab = 1
                                            }
                                        )) {
                                            AppointmentRow(appointment: apt)
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 6)
                    }
                    .navigationTitle("Onicotech")
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button(action: {
                                Task {
                                    await appointmentsVM.loadAppointments()
                                }
                            }) {
                                if appointmentsVM.isLoading {
                                    ProgressView()
                                        .tint(Color.accentColor)
                                } else {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.caption2)
                                }
                            }
                            .accessibilityLabel("Aggiorna")
                        }
                    }
                }
                .tag(0)
                
                // Tab 2: Dedicated Nail Curing Timer
                NavigationStack {
                    CuringTimerView()
                }
                .tag(1)
            }
            .task {
                await appointmentsVM.loadAppointments()
            }
        }
    }
}

// MARK: - Appointment Row Subview
private struct AppointmentRow: View {
    let appointment: WatchAppointment
    
    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(appointment.isCompleted ? Color.green : (appointment.isPending ? Color.orange : Color.blue))
                .frame(width: 6, height: 6)
            
            VStack(alignment: .leading, spacing: 1) {
                Text(appointment.clientName)
                    .font(.caption2.bold())
                    .lineLimit(1)
                
                Text(appointment.serviceName)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            
            Spacer()
            
            if appointment.hasAllergies {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption2)
                    .foregroundStyle(.red)
                    .accessibilityLabel("Allergie segnalate")
            }
            
            Text(appointment.startTime)
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Unauthenticated Watch View
private struct UnauthenticatedWatchView: View {
    @EnvironmentObject var sessionManager: WatchSessionManager
    
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "applewatch.and.arrow.forward")
                .font(.title2)
                .foregroundStyle(Color.accentColor)
            
            Text("Onicotech")
                .font(.headline)
                .fontWeight(.bold)
            
            Text("Apri l'app su iPhone per sincronizzare il tuo salone.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            
            Button("Sincronizza") {
                sessionManager.requestPhoneSync()
            }
            .font(.caption.bold())
            .tint(Color.accentColor)
        }
        .padding()
    }
}
