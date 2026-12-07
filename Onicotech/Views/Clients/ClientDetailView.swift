import SwiftUI
import Kingfisher

enum AppointmentFilter: String, CaseIterable {
    case upcoming = "Prossimi"
    case past = "Passati"
    case all = "Tutti"
}

struct ClientDetailView: View {
    private let initialClient: Client
    var clientViewModel: ClientViewModel
    
    init(client: Client, clientViewModel: ClientViewModel) {
        self.initialClient = client
        self.clientViewModel = clientViewModel
    }
    
    private var client: Client {
        if let id = initialClient.id,
           let fresh = clientViewModel.clients.first(where: { $0.id == id }) {
            return fresh
        }
        return initialClient
    }
    
    @State private var appointments: [Appointment] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var showError = false
    @State private var selectedFilter: AppointmentFilter = .upcoming
    @State private var showingEditSheet = false
    @State private var showingDeleteAlert = false
    @State private var isDeleting = false
    @Environment(\.dismiss) private var dismiss
    @State private var selectedPhoto: Photo?
    @State private var showingAddAppointmentSheet = false
    @State private var appointmentViewModel = AppointmentViewModel()
    @State private var allPromotions: [Promotion] = []
    @State private var nailPhotos: [Photo] = []
    @State private var isLoadingNailPhotos = false
    
    private var filteredAppointments: [Appointment] {
        let today = currentDateString()
        switch selectedFilter {
        case .upcoming:
            return appointments
                .filter { $0.date >= today && $0.status != .cancelled }
                .sorted { ($0.date, $0.startTime) < ($1.date, $0.startTime) }
        case .past:
            return appointments
                .filter { $0.date < today }
                .sorted { ($0.date, $0.startTime) > ($1.date, $1.startTime) }
        case .all:
            return appointments
        }
    }
    
    private var tagColor: Color {
        switch (client.customerTag ?? "").lowercased() {
        case "vip": return .orange
        case "nuova cliente", "nuova": return .purple
        case "fedele": return .green
        case "super puntuale", "puntuale": return .blue
        case "esigente": return .indigo
        default: return .secondary
        }
    }
    
    private var filteredNailPhotos: [Photo] {
        return nailPhotos
            .filter { photo in
                appointments.isEmpty || appointments.contains { $0.id == photo.appointmentId }
            }
            .sorted { $0.createdAt > $1.createdAt }
    }
    
    var body: some View {
        List {
            // Scheda Tecnica Nail & Sicurezza
            Section {
                if let allergies = client.allergies, !allergies.isEmpty {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.title3)
                            .foregroundStyle(.red)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("ATTENZIONE ALLERGIE / SICUREZZA")
                                .font(.caption.bold())
                                .foregroundStyle(.red)
                            Text(allergies)
                                .font(.subheadline.bold())
                                .foregroundStyle(.primary)
                        }
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(Color.red.opacity(0.08))
                }
                
                if let tag = client.customerTag, !tag.isEmpty {
                    HStack {
                        Label("Tag Profilo", systemImage: "person.crop.circle.badge.checkmark")
                        Spacer()
                        Text(tag)
                            .font(.subheadline.bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(tagColor.opacity(0.15))
                            .foregroundStyle(tagColor)
                            .clipShape(Capsule())
                    }
                }
                
                if let nailType = client.nailType, !nailType.isEmpty {
                    HStack {
                        Label("Tipologia Unghia", systemImage: "sparkles")
                        Spacer()
                        Text(nailType)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                    }
                }
                
                if let shape = client.preferredShape, !shape.isEmpty {
                    HStack {
                        Label("Forma Preferita", systemImage: "hand.raised")
                        Spacer()
                        Text(shape)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                    }
                }
                
                if let techNotes = client.technicalNotes, !techNotes.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Basi, Costruttore e Colori", systemImage: "paintpalette")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(techNotes)
                            .font(.subheadline)
                    }
                }
                
                if (client.nailType ?? "").isEmpty &&
                   (client.allergies ?? "").isEmpty &&
                   (client.preferredShape ?? "").isEmpty &&
                   (client.technicalNotes ?? "").isEmpty &&
                   (client.customerTag ?? "").isEmpty {
                    Button {
                        showingEditSheet = true
                    } label: {
                        Label("Compila Scheda Tecnica Nail", systemImage: "plus.circle")
                            .font(.subheadline)
                            .foregroundStyle(.purple)
                    }
                }
            } header: {
                Text("Scheda Tecnica Nail & Sicurezza")
            }
            
            // Client info section
            Section {
                if let phone = client.phone, !phone.isEmpty {
                    HStack {
                        Label("Telefono", systemImage: client.isPhoneMasked == true ? "lock.fill" : "phone")
                        Spacer()
                        if client.isPhoneMasked == true {
                            Text(phone)
                                .font(.system(.body, design: .monospaced))
                                .foregroundStyle(.secondary)
                        } else if let telURL = ContactURLHelper.telURL(from: phone) {
                            Link(phone, destination: telURL)
                                .foregroundStyle(.blue)
                        } else {
                            Text(phone)
                                .foregroundStyle(.primary)
                        }
                    }
                }
                
                if let email = client.email, !email.isEmpty {
                    HStack {
                        Label("Email", systemImage: "envelope")
                        Spacer()
                        if let mailURL = ContactURLHelper.mailtoURL(from: email) {
                            Link(email, destination: mailURL)
                                .foregroundStyle(.blue)
                        } else {
                            Text(email)
                                .foregroundStyle(.primary)
                        }
                    }
                }
                
                if let bday = client.formattedBirthDate {
                    HStack {
                        Label("Compleanno", systemImage: "gift.fill")
                        Spacer()
                        Text("🎂 \(bday)")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.pink)
                    }
                }
                
                if let notes = client.notes, !notes.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Note", systemImage: "note.text")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(notes)
                    }
                }
                
                if client.phone == nil && client.email == nil && client.notes == nil && client.formattedBirthDate == nil {
                    Text("Nessun dettaglio aggiuntivo")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Informazioni")
            }
            
            Section("Promozioni") {
                let clientPromos = allPromotions.filter { client.promotionIds.contains($0.id) }
                if clientPromos.isEmpty {
                    Text("Nessuna promozione associata")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(clientPromos) { promo in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(promo.name)
                                    .font(.subheadline)
                                if let desc = promo.description, !desc.isEmpty {
                                    Text(desc)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Text("-\(Int(promo.discountPercent))%")
                                .font(.subheadline)
                                .fontWeight(.medium)
                                .foregroundStyle(.green)
                        }
                    }
                }
            }
            
            // Nail Photo Timeline / Gallery Section
            Section("Timeline Foto Unghie") {
                if filteredNailPhotos.isEmpty {
                    if nailPhotos.isEmpty {
                        ContentUnavailableView(
                            "Nessuna foto appuntamento",
                            systemImage: "photo.on.rectangle.angled",
                            description: Text("Non ci sono foto di trattamenti per questo cliente")
                        )
                        .frame(minHeight: 150)
                    } else {
                        // Photos exist but none match current filter
                        PhotoHorizontalList(photos: nailPhotos, onPhotoSelected: { photo in
                            selectedPhoto = photo
                        })
                    }
                } else {
                    // Show the timeline/tiled view with filtered photos
                    TimelineGalleryView(photos: filteredNailPhotos) { photo in
                        selectedPhoto = photo
                    }
                }
            }
            .listRowBackground(Color.secondary.opacity(0.03))
            
            // Filter picker + appointments
            Section {
                Picker("Filtro", selection: $selectedFilter) {
                    ForEach(AppointmentFilter.allCases, id: \.self) { filter in
                        Text(filter.rawValue).tag(filter)
                    }
                }
                .pickerStyle(.segmented)
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                
                if isLoading {
                    HStack {
                        Spacer()
                        ProgressView()
                        Spacer()
                    }
                } else if filteredAppointments.isEmpty {
                    ContentUnavailableView(
                        emptyMessage,
                        systemImage: "calendar",
                        description: Text(emptyDescription)
                    )
                    .frame(minHeight: 150)
                } else {
                    ForEach(filteredAppointments) { appointment in
                        if let appointmentId = appointment.id {
                            NavigationLink(destination: AppointmentDetailView(
                                appointmentId: appointmentId,
                                initialAppointment: appointment,
                                viewModel: appointmentViewModel
                            )) {
                                AppointmentRowCompact(appointment: appointment)
                            }
                        } else {
                            AppointmentRowCompact(appointment: appointment)
                        }
                    }
                }
            } header: {
                Text("Appuntamenti (\(filteredAppointments.count))")
            }
        }
        .navigationTitle(client.fullName)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button {
                        showingAddAppointmentSheet = true
                    } label: {
                        Label("Nuovo Appuntamento", systemImage: "calendar.badge.plus")
                    }
                    Button {
                        showingEditSheet = true
                    } label: {
                        Label("Modifica Cliente", systemImage: "pencil")
                    }
                    Divider()
                    Button(role: .destructive) {
                        showingDeleteAlert = true
                    } label: {
                        Label("Elimina Cliente", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Azioni cliente")
            }
        }
        .sheet(isPresented: $showingEditSheet) {
            ClientFormView(viewModel: clientViewModel, client: client)
        }
        .alert("Eliminare il cliente?", isPresented: $showingDeleteAlert) {
            Button("Annulla", role: .cancel) { }
            Button("Elimina", role: .destructive) {
                if let id = client.id {
                    isDeleting = true
                    Task {
                        let ok = await clientViewModel.deleteClient(id: id)
                        isDeleting = false
                        if ok {
                            Haptics.play(.warning)
                            dismiss()
                        }
                    }
                }
            }
        } message: {
            Text("Vuoi eliminare definitivamente \(client.fullName)?")
        }
        .alert("Errore", isPresented: $showError) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(errorMessage ?? "Si è verificato un errore durante il caricamento.")
        }
#if os(iOS)
        .fullScreenCover(item: $selectedPhoto) { photo in
            FullscreenPhotoViewer(photos: nailPhotos, initialPhoto: photo, title: "Galleria Cliente")
        }
#else
        .sheet(item: $selectedPhoto) { photo in
            FullscreenPhotoViewer(photos: nailPhotos, initialPhoto: photo, title: "Galleria Cliente")
        }
#endif
        .sheet(isPresented: $showingAddAppointmentSheet) {
            Task { await loadAppointments() }
        } content: {
            AppointmentFormView(
                viewModel: appointmentViewModel,
                preselectedClientId: client.id
            )
        }
        .refreshable {
            Haptics.play(.light)
            await loadAppointments()
            await loadPromotions()
            await loadNailPhotos()
            Haptics.play(.success)
        }
        .task {
            await loadAppointments()
            await loadPromotions()
            await loadNailPhotos()
        }
    }
    
    private var emptyMessage: String {
        switch selectedFilter {
        case .upcoming: return "Nessun appuntamento futuro"
        case .past: return "Nessun appuntamento passato"
        case .all: return "Nessun appuntamento"
        }
    }
    
    private var emptyDescription: String {
        switch selectedFilter {
        case .upcoming: return "Non ci sono appuntamenti programmati"
        case .past: return "Nessun appuntamento completato"
        case .all: return "Questo cliente non ha ancora appuntamenti"
        }
    }
    
    private func loadAppointments() async {
        isLoading = true
        do {
            guard let clientId = client.id else { return }
            appointments = try await APIClient.shared.getClientAppointments(clientId: clientId)
        } catch {
            errorMessage = error.localizedDescription
            showError = true
        }
        isLoading = false
    }
    
    private func loadPromotions() async {
        do {
            allPromotions = try await APIClient.shared.getActivePromotions()
        } catch {
            // Non-blocking supplementary promotions
        }
    }
    
    private func loadNailPhotos() async {
        isLoadingNailPhotos = true
        do {
            guard let clientId = client.id else { return }
            nailPhotos = try await APIClient.shared.getClientNailPhotos(clientId: clientId)
        } catch {
            errorMessage = error.localizedDescription
            showError = true
            nailPhotos = []
        }
        isLoadingNailPhotos = false
    }
    
    private func currentDateString() -> String {
        DateFormatter.iso8601DateOnly.string(from: .now)
    }
}

// MARK: - Timeline Gallery View
struct TimelineGalleryView: View {
    let photos: [Photo]
    let onSelectPhoto: (Photo) -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Date/header info
            HStack {
                Image(systemName: "photo.on.rectangle")
                    .font(.caption)
                    .foregroundStyle(Color.accentColor)
                
                Text("\(photos.count) foto appuntamento")
                    .font(.subheadline.bold())
                    .foregroundStyle(.primary)
                
                Spacer()
            }
            
            // Photo grid
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 80))], spacing: 10) {
                ForEach(photos) { photo in
                    Button {
                        Haptics.play(.light)
                        onSelectPhoto(photo)
                    } label: {
                        VStack(alignment: .center, spacing: 6) {
                            KFImage(URL(string: photo.thumbnailUrl))
                                .placeholder {
                                    Rectangle()
                                        .fill(Color.gray.opacity(0.1))
                                        .aspectRatio(1, contentMode: .fill)
                                }
                                .resizable()
                                .scaledToFill()
                                .frame(width: 80, height: 80)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            
                            // Type badge
                            HStack(spacing: 4) {
                                Image(systemName: badgeIconForType(photo.type))
                                    .font(.caption2)
                                    .foregroundStyle(.white)
                                    .padding(3)
                                    .background(Color.black.opacity(0.6))
                                    .clipShape(Circle())
                                Text(typeLabel(photo.type))
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.1))
                            .clipShape(Capsule())
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Foto \(typeLabel(photo.type))")
                    .accessibilityHint("Tocca per aprire a schermo intero")
                    .contextMenu {
                        Button {
                            onSelectPhoto(photo)
                        } label: {
                            Label("Apri a schermo intero", systemImage: "arrow.up.left.and.arrow.down.right")
                        }
                    }
                }
            }
        }
        .padding(10)
        .background(Color.secondary.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
    
    private func typeLabel(_ type: String) -> String {
        switch type.lowercased() {
        case "before": return "Prima"
        case "after": return "Dopo"
        default: return "Altro"
        }
    }
    
    private func badgeIconForType(_ type: String) -> String {
        switch type.lowercased() {
        case "before": return "arrow.left.circle.fill"
        case "after": return "arrow.right.circle.fill"
        default: return "photo.fill"
        }
    }
}

// MARK: - Compact row for client detail list
struct AppointmentRowCompact: View {
    let appointment: Appointment
    
    var statusColor: Color {
        appointment.status?.semanticColor ?? .gray
    }
    
    var body: some View {
        HStack {
            // Date badge
            VStack(spacing: 2) {
                Text(dayString)
                    .font(.title2)
                    .fontWeight(.bold)
                Text(monthString)
                    .font(.caption)
                    .textCase(.uppercase)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 44)
            
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(appointment.timeRange)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .monospacedDigit()
                    if let status = appointment.status {
                        Image(systemName: status.iconName)
                            .font(.caption)
                            .foregroundStyle(statusColor)
                    }
                    if let salon = appointment.salon {
                        SalonBadge(name: salon.name, isDefault: salon.isDefault)
                    }
                }
                if let services = appointment.services, !services.isEmpty {
                    Text(services.map(\.name).joined(separator: ", "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            
            Spacer()
            
            Text(appointment.formattedFinalPrice)
                .font(.subheadline)
                .fontWeight(.medium)
                .monospacedDigit()
            
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 2)
    }
    
    private var dayString: String {
        let components = appointment.date.split(separator: "-")
        return components.count == 3 ? String(components[2]) : ""
    }
    
    private var monthString: String {
        let months = ["", "Gen", "Feb", "Mar", "Apr", "Mag", "Giu", "Lug", "Ago", "Set", "Ott", "Nov", "Dic"]
        let components = appointment.date.split(separator: "-")
        guard components.count == 3, let m = Int(components[1]), m >= 1, m <= 12 else { return "" }
        return months[m]
    }
}

// MARK: - Preview
#Preview {
    NavigationStack {
        ClientDetailView(
            client: Client(
                firstName: "Mario",
                lastName: "Rossi",
                nailType: "Standard / Naturale",
                allergies: "HEMA-Free, Acrilati",
                preferredShape: "Mandorla",
                technicalNotes: "Base coat: OPI Natural Nail Base Coat\nBuilder: IBD Builder Gel Clear\nColore: OPI Bubble Bath",
                customerTag: "Fedele"
            ),
            clientViewModel: ClientViewModel()
        )
        .navigationTitle("Scheda Cliente")
    }
}