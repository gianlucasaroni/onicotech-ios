import SwiftUI
import Kingfisher
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

struct AppointmentDetailView: View {
    let appointmentId: UUID
    let initialAppointment: Appointment
    var viewModel: AppointmentViewModel
    var isModal: Bool = false
    
    @EnvironmentObject var salonManager: SalonManager
    @Environment(\.dismiss) private var dismiss
    
    @State private var detailedAppointment: Appointment?
    @State private var salonStaff: [SalonMember] = []
    @State private var clientViewModel = ClientViewModel()
    @State private var showingCancelConfirm = false
    @State private var showingRejectConfirm = false
    @State private var showingCheckoutSheet = false
    @State private var showEditSheet = false
    @State private var localErrorMessage: String? = nil
    @State private var showLocalError = false
    
    // Photos & Before/After upload state
    @State private var photos: [Photo] = []
    @State private var selectedPhoto: Photo?
    @State private var photoToDelete: Photo?
    @State private var showingDeletePhotoConfirm = false
    @State private var selectedPhotoType: String = "after"
    @State private var showSourcePicker = false
    @State private var showGallery = false
    @State private var showCamera = false
    #if os(iOS)
    @State private var inputImage: UIImage?
    #else
    @State private var inputImageData: Data?
    #endif
    @State private var isUploading = false
    
    private var appointment: Appointment {
        if let detailed = detailedAppointment {
            return detailed
        }
        if let live = viewModel.appointments.first(where: { $0.id == appointmentId }) {
            return live
        }
        return initialAppointment
    }
    
    private var assignedStaffMember: SalonMember? {
        if let staff = appointment.staffMember {
            return staff
        }
        if let staffId = appointment.staffMemberId {
            return salonStaff.first(where: { $0.id == staffId })
        }
        return nil
    }
    
    var statusColor: Color {
        appointment.status?.semanticColor ?? .gray
    }
    
    private var hasServices: Bool {
        !(appointment.services?.isEmpty ?? true)
    }
    
    private var hasProducts: Bool {
        !(appointment.products?.isEmpty ?? true)
    }

    var body: some View {
        List {
            // Status & Time
            Section {
                if let salon = appointment.salon {
                    HStack {
                        Label("Sede", systemImage: "building.2")
                        Spacer()
                        Text(salon.name)
                            .fontWeight(.medium)
                        if let city = salon.city, !city.isEmpty {
                            Text("(\(city))")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                
                HStack {
                    Label("Operatrice", systemImage: "person.badge.shield.checkmark")
                    Spacer()
                    if let staff = assignedStaffMember {
                        HStack(spacing: 6) {
                            if let color = staff.color, !color.isEmpty {
                                Circle()
                                    .fill(Color(hex: color))
                                    .frame(width: 8, height: 8)
                            }
                            Text(staff.displayName)
                                .fontWeight(.medium)
                        }
                    } else {
                        Text("Non assegnata")
                            .foregroundStyle(.secondary)
                    }
                }
                
                HStack {
                    Label("Data", systemImage: "calendar")
                    Spacer()
                    Text(formattedDate)
                }
                
                HStack {
                    Label("Orario", systemImage: "clock")
                    Spacer()
                    Text(appointment.timeRange)
                        .monospacedDigit()
                }
                
                if let status = appointment.status {
                    HStack {
                        Label("Stato", systemImage: status.iconName)
                        Spacer()
                        Text(status.displayName)
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(statusColor.opacity(0.12))
                            .foregroundStyle(statusColor)
                            .clipShape(Capsule())
                    }
                }
                
                if let paymentLabel = appointment.paymentMethodDisplay {
                    HStack {
                        Label("Pagamento", systemImage: "creditcard")
                        Spacer()
                        Text(paymentLabel)
                            .fontWeight(.medium)
                            .foregroundStyle(.green)
                    }
                }
            }
            
            // Quick Status Actions
            if appointment.status == .pending {
                Section("Gestione Richiesta Online") {
                    Button {
                        Task {
                            let ok = await viewModel.confirmAppointment(id: appointmentId)
                            if ok {
                                Haptics.play(.success)
                                await loadAppointmentDetail()
                            } else {
                                localErrorMessage = viewModel.errorMessage
                                showLocalError = true
                            }
                        }
                    } label: {
                        HStack {
                            Spacer()
                            Label("Approva Prenotazione Online", systemImage: "checkmark.circle.fill")
                                .fontWeight(.semibold)
                            Spacer()
                        }
                    }
                    .tint(.green)
                    
                    Button(role: .destructive) {
                        Haptics.play(.warning)
                        showingRejectConfirm = true
                    } label: {
                        HStack {
                            Spacer()
                            Label("Rifiuta Prenotazione", systemImage: "xmark.circle")
                            Spacer()
                        }
                    }
                }
            } else if appointment.status == .scheduled {
                Section {
                    Button {
                        Haptics.play(.light)
                        showingCheckoutSheet = true
                    } label: {
                        HStack {
                            Spacer()
                            Label("Completa e Incassa", systemImage: "checkmark.seal.fill")
                                .fontWeight(.semibold)
                            Spacer()
                        }
                    }
                    .tint(Color.ctaGreen)
                    
                    Button {
                        Haptics.play(.warning)
                        showingCancelConfirm = true
                    } label: {
                        HStack {
                            Spacer()
                            Label("Annulla Appuntamento", systemImage: "xmark.circle")
                            Spacer()
                        }
                    }
                    .tint(.orange)
                }
            }
            
            // Client
            if let client = appointment.client {
                Section("Cliente") {
                    NavigationLink(destination: ClientDetailView(client: client, clientViewModel: clientViewModel)) {
                        HStack {
                            Label(client.fullName, systemImage: "person")
                                .foregroundStyle(.primary)
                            Spacer()
                            if let tag = client.customerTag, !tag.isEmpty {
                                Text(tag)
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.accentColor.opacity(0.15))
                                    .foregroundStyle(Color.accentColor)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    .accessibilityHint("Apre la scheda tecnica e lo storico della cliente")
                    
                    if let allergies = client.allergies, !allergies.isEmpty {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(Color.allergyAlert)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("ATTENZIONE ALLERGIE / SICUREZZA")
                                    .font(.caption2.bold())
                                    .foregroundStyle(Color.allergyAlert)
                                Text(allergies)
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.primary)
                            }
                        }
                        .padding(.vertical, 2)
                        .listRowBackground(Color.allergyAlert.opacity(0.08))
                    }
                    
                    if let nailType = client.nailType, !nailType.isEmpty {
                        HStack {
                            Label("Tipologia Unghie", systemImage: "sparkles")
                            Spacer()
                            Text(nailType + (client.preferredShape.map { " • \($0)" } ?? ""))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    
                    if let techNotes = client.technicalNotes, !techNotes.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Label("Note Tecniche & Basi", systemImage: "paintpalette")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(techNotes)
                                .font(.subheadline)
                        }
                    }
                    
                    if let phone = client.phone, !phone.isEmpty, client.isPhoneMasked != true {
                        HStack(spacing: 12) {
                            if let telURL = ContactURLHelper.telURL(from: phone) {
                                Link(destination: telURL) {
                                    Label("Chiama", systemImage: "phone.fill")
                                        .font(.headline)
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .background(Color.blue.opacity(0.12))
                                        .foregroundStyle(.blue)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                                .buttonStyle(.plain)
                            }

                            if let waURL = whatsappURL(phone: phone) {
                                Link(destination: waURL) {
                                    Label("WhatsApp", systemImage: "message.fill")
                                        .font(.headline)
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .background(Color.ctaGreen.opacity(0.14))
                                        .foregroundStyle(Color.ctaGreen)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                        
                        if let staff = assignedStaffMember, let staffURL = staffWhatsappURL(staff: staff) {
                            Link(destination: staffURL) {
                                Label("Invia Scheda ad Operatrice (\(staff.displayName))", systemImage: "arrowshape.turn.up.right.fill")
                                    .font(.subheadline)
                                    .fontWeight(.medium)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(Color.accentColor.opacity(0.12))
                                    .foregroundStyle(Color.accentColor)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                            .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 8, trailing: 16))
                        }
                    }
                }
            }
            
            // Services
            if let services = appointment.services, !services.isEmpty {
                Section("Servizi") {
                    ForEach(services) { service in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(service.name)
                                    .font(.body)
                                Text(service.formattedDuration)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(service.formattedPrice)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }
            }
            
            // Reserved Products
            if let products = appointment.products, !products.isEmpty {
                Section("Prodotti Riservati (Ritiro in Salone)") {
                    ForEach(products) { item in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(item.quantity)x \(item.displayName)")
                                    .font(.body)
                                if let cat = item.displayCategory, !cat.isEmpty {
                                    Text(cat)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Text(item.formattedSubtotal)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }
            }
            
            // Single Unified Economic Summary (eliminates duplicate "Totale da Saldare")
            if hasServices || hasProducts {
                Section("Riepilogo Economico") {
                    let hasDiscount = (appointment.discountAmount ?? 0) > 0
                    if hasDiscount || hasProducts {
                        HStack {
                            Text(hasProducts ? "Subtotale (Servizi + Prodotti)" : "Subtotale Servizi")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(appointment.formattedTotalPrice)
                                .foregroundStyle(.secondary)
                                .strikethrough(hasDiscount)
                                .monospacedDigit()
                        }
                    }
                    
                    if let discount = appointment.discountAmount, discount > 0 {
                        HStack {
                            Text(appointment.promotion.map { "Sconto (\($0.name))" } ?? "Sconto Applicato")
                                .foregroundStyle(.green)
                            Spacer()
                            Text(appointment.formattedDiscountAmount)
                                .fontWeight(.medium)
                                .foregroundStyle(.green)
                                .monospacedDigit()
                        }
                    }
                    
                    HStack {
                        Text(appointment.status == .completed ? "Totale Incassato" : "Totale da Saldare")
                            .fontWeight(.bold)
                        Spacer()
                        Text(appointment.formattedFinalPrice)
                            .fontWeight(.bold)
                            .foregroundStyle(appointment.status == .completed ? Color.green : Color.accentColor)
                            .monospacedDigit()
                    }
                }
            }
            
            // Photos (with Before/After picker & deletion)
            Section("Galleria") {
                PhotoHorizontalList(
                    photos: photos,
                    isUploading: isUploading,
                    size: 100,
                    onPhotoSelected: { photo in
                        selectedPhoto = photo
                    },
                    onPhotoDeleted: { photo in
                        photoToDelete = photo
                        showingDeletePhotoConfirm = true
                    }
                )
                
                Picker("Tipo Foto", selection: $selectedPhotoType) {
                    Text("Prima").tag("before")
                    Text("Dopo").tag("after")
                }
                .pickerStyle(.segmented)
                
                Button {
                    showSourcePicker = true
                } label: {
                    Label(
                        selectedPhotoType == "before" ? "Aggiungi Foto (Prima)" : "Aggiungi Foto (Dopo)",
                        systemImage: "camera"
                    )
                }
                .disabled(isUploading)
            }
            
            // Notes
            if let notes = appointment.notes, !notes.isEmpty {
                Section("Note") {
                    Text(notes)
                }
            }
        }
        .navigationTitle("Dettaglio Appuntamento")
        .inlineNavigationTitle()
        .toolbar {
            if isModal {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Chiudi") { dismiss() }
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Modifica") {
                    Haptics.play(.light)
                    showEditSheet = true
                }
            }
        }
        .sheet(isPresented: $showEditSheet, onDismiss: {
            Task {
                await loadAppointmentDetail()
                await loadStaffIfNeeded()
            }
        }) {
            AppointmentFormView(viewModel: viewModel, appointment: appointment) { updated in
                detailedAppointment = updated
            }
        }
        .sheet(isPresented: $showingCheckoutSheet) {
            AppointmentCheckoutSheet(appointment: appointment, viewModel: viewModel) { updated in
                detailedAppointment = updated
            }
        }
        .confirmationDialog(
            "Annullare l'appuntamento?",
            isPresented: $showingCancelConfirm,
            titleVisibility: .visible
        ) {
            Button("Annulla Appuntamento", role: .destructive) {
                Task {
                    let ok = await viewModel.cancelAppointment(id: appointmentId)
                    if ok {
                        Haptics.play(.warning)
                        await loadAppointmentDetail()
                    } else {
                        localErrorMessage = viewModel.errorMessage
                        showLocalError = true
                    }
                }
            }
            Button("Indietro", role: .cancel) { }
        } message: {
            Text("L'orario tornerà disponibile e l'appuntamento verrà segnato come annullato.")
        }
        .confirmationDialog(
            "Rifiutare la prenotazione online?",
            isPresented: $showingRejectConfirm,
            titleVisibility: .visible
        ) {
            Button("Rifiuta Richiesta", role: .destructive) {
                Task {
                    let ok = await viewModel.cancelAppointment(id: appointmentId)
                    if ok {
                        Haptics.play(.warning)
                        await loadAppointmentDetail()
                    } else {
                        localErrorMessage = viewModel.errorMessage
                        showLocalError = true
                    }
                }
            }
            Button("Indietro", role: .cancel) { }
        } message: {
            Text("La richiesta di prenotazione online verrà rifiutata.")
        }
        .alert("Eliminare la foto?", isPresented: $showingDeletePhotoConfirm) {
            Button("Annulla", role: .cancel) { photoToDelete = nil }
            Button("Elimina", role: .destructive) {
                if let target = photoToDelete {
                    photoToDelete = nil
                    deletePhoto(target)
                }
            }
        } message: {
            Text("Questa foto verrà eliminata definitivamente dalla galleria dell'appuntamento.")
        }
        .alert("Errore", isPresented: $showLocalError) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(localErrorMessage ?? "Si è verificato un errore imprevisto.")
        }
        #if os(iOS)
        .photoSourcePicker(
            showSourcePicker: $showSourcePicker,
            showGallery: $showGallery,
            showCamera: $showCamera,
            selectedImage: $inputImage
        )
        .fullScreenCover(item: $selectedPhoto) { photo in
            FullscreenPhotoViewer(
                photos: photos,
                initialPhoto: photo,
                title: "Galleria",
                onDelete: { target in
                    deletePhoto(target)
                }
            )
        }
        .onChange(of: inputImage) {
            uploadSelectedImage()
        }
        #else
        .photoSourcePicker(
            showSourcePicker: $showSourcePicker,
            showGallery: $showGallery,
            showCamera: $showCamera,
            selectedImageData: $inputImageData
        )
        .sheet(item: $selectedPhoto) { photo in
            FullscreenPhotoViewer(
                photos: photos,
                initialPhoto: photo,
                title: "Galleria",
                onDelete: { target in
                    deletePhoto(target)
                }
            )
        }
        .onChange(of: inputImageData) {
            uploadSelectedImage()
        }
        #endif
        .task {
            await loadAppointmentDetail()
            await loadStaffIfNeeded()
            await loadPhotos()
        }
        .refreshable {
            Haptics.play(.light)
            await loadAppointmentDetail()
            await loadStaffIfNeeded()
            await loadPhotos()
            Haptics.play(.success)
        }
    }
    
    private func loadAppointmentDetail() async {
        do {
            let fetched = try await APIClient.shared.getAppointment(id: appointmentId)
            detailedAppointment = fetched
            if fetched.staffMember == nil && fetched.staffMemberId != nil {
                await loadStaffIfNeeded(salonId: fetched.salonId ?? appointment.salonId)
            }
        } catch {
            localErrorMessage = error.localizedDescription
            showLocalError = true
        }
    }
    
    private func loadStaffIfNeeded(salonId: UUID? = nil) async {
        let targetSalonId = salonId ?? appointment.salonId ?? salonManager.selectedSalonId
        guard let targetSalonId else { return }
        do {
            salonStaff = try await APIClient.shared.getSalonStaff(salonId: targetSalonId)
        } catch {
            // Non-blocking supplementary metadata
        }
    }
    
    private func loadPhotos() async {
        do {
            photos = try await APIClient.shared.getAppointmentPhotos(appointmentId: appointmentId)
        } catch {
            localErrorMessage = error.localizedDescription
            showLocalError = true
        }
    }
    
    private func uploadSelectedImage() {
        #if os(iOS)
        guard let inputImage = inputImage else { return }
        guard let imageData = inputImage.jpegData(compressionQuality: 0.8) else { return }
        #else
        guard let imageData = inputImageData else { return }
        #endif
        
        let uploadType = selectedPhotoType
        isUploading = true
        Task {
            do {
                let newPhoto = try await APIClient.shared.uploadPhoto(appointmentId: appointmentId, image: imageData, type: uploadType)
                photos.insert(newPhoto, at: 0)
                #if os(iOS)
                self.inputImage = nil
                #else
                self.inputImageData = nil
                #endif
                isUploading = false
                Haptics.play(.success)
            } catch {
                #if os(iOS)
                self.inputImage = nil
                #else
                self.inputImageData = nil
                #endif
                isUploading = false
                localErrorMessage = error.localizedDescription
                showLocalError = true
                Haptics.play(.error)
            }
        }
    }
    
    private func deletePhoto(_ photo: Photo) {
        Task {
            do {
                try await APIClient.shared.deletePhoto(id: photo.id)
                if let index = photos.firstIndex(of: photo) {
                    photos.remove(at: index)
                }
                Haptics.play(.warning)
            } catch {
                localErrorMessage = error.localizedDescription
                showLocalError = true
                Haptics.play(.error)
            }
        }
    }
    
    private var formattedDate: String {
        DateFormatting.italianDate(from: appointment.date)
    }
    
    private func whatsappURL(phone: String) -> URL? {
        let clientName = appointment.client?.firstName ?? "Cliente"
        let salon = appointment.salon ?? salonManager.selectedSalon
        let salonName = salon?.name ?? "Onicotech"
        let location: String
        if let fullAddr = salon?.fullAddress, !fullAddr.isEmpty {
            location = "\(salonName) (\(fullAddr))"
        } else {
            location = salonName
        }
        
        let isStaffSender = salonManager.activeRole == "staff"
        let assignedStaffName = assignedStaffMember?.displayName
        
        var msg = ""
        if isStaffSender {
            let staffName = assignedStaffName ?? "la tua operatrice"
            msg = "Ciao \(clientName)! ✨\nSono \(staffName) di \(salonName).\nTi ricordo il tuo appuntamento per \(formattedDate) alle ore \(appointment.startTime).\n\n"
        } else if let staffName = assignedStaffName {
            msg = "Ciao \(clientName)! ✨\nTi ricordiamo il tuo appuntamento con la nostra operatrice \(staffName) presso \(salonName):\n\n📅 Data: \(formattedDate)\n⏰ Orario: ore \(appointment.startTime)\n"
        } else {
            msg = "Ciao \(clientName)! ✨\nTi ricordiamo il tuo appuntamento presso \(salonName):\n\n📅 Data: \(formattedDate)\n⏰ Orario: ore \(appointment.startTime)\n"
        }
        
        if let services = appointment.services, !services.isEmpty {
            let sList = services.map { $0.name }.joined(separator: ", ")
            msg += "💅 Trattamenti: \(sList)\n"
        }
        msg += "📍 Sede: \(location)\n"
        
        if let apptId = appointment.id {
            msg += "📲 Scheda e calendario: \(APIClient.baseWebURL)/book/\(apptId.uuidString.lowercased())\n"
        }
        
        if isStaffSender {
            let staffName = assignedStaffMember?.displayName ?? ""
            msg += "\nA presto, \(staffName)! 💅✨"
        } else {
            msg += "\nIl team di \(salonName) 💅✨"
        }
        
        return ContactURLHelper.whatsappURL(phone: phone, message: msg)
    }
    
    private func staffWhatsappURL(staff: SalonMember) -> URL? {
        let clientName = appointment.client?.fullName ?? "Cliente"
        let clientPhone = appointment.client?.phone ?? ""
        let salon = appointment.salon ?? salonManager.selectedSalon
        let salonName = salon?.name ?? "Onicotech"
        
        var msg = "Ciao \(staff.displayName)! ✨\nTi è stato assegnato un appuntamento in salone:\n\n"
        msg += "👤 Cliente: \(clientName)\(clientPhone.isEmpty ? "" : " (" + clientPhone + ")")\n"
        msg += "📅 Data: \(formattedDate) ore \(appointment.startTime)\n"
        if let services = appointment.services, !services.isEmpty {
            let sList = services.map { $0.name }.joined(separator: ", ")
            msg += "💅 Trattamenti: \(sList)\n"
        }
        msg += "📍 Sede: \(salonName)\n"
        if let notes = appointment.notes, !notes.isEmpty {
            msg += "📝 Note: \(notes)\n"
        }
        if let apptId = appointment.id {
            msg += "📲 Scheda appuntamento: \(APIClient.baseWebURL)/book/\(apptId.uuidString.lowercased())\n"
        }
        msg += "\nBuon lavoro! 💅"
        
        return ContactURLHelper.whatsappURL(phone: nil, message: msg)
    }
}
