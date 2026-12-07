import SwiftUI
import Kingfisher
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

struct ExpenseFormView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var salonManager: SalonManager
    
    var expense: Expense?
    var onSave: () -> Void
    var onSavedExpense: ((Expense) -> Void)? = nil
    
    @State private var description = ""
    @State private var amountText = ""
    @State private var category: ExpenseCategory = .other
    @State private var paymentMethod: PaymentMethod = .cash
    @State private var selectedSalonId: UUID?
    @State private var date = Date()
    @State private var isRecurring = false
    @State private var notes = ""
    @State private var isSaving = false
    @State private var errorMessage: String? = nil
    @State private var showError = false
    
    // Photo states
    @State private var showSourcePicker = false
    @State private var showGallery = false
    @State private var showCamera = false
    @State private var pendingImages: [Data] = []
    @State private var existingPhotos: [ExpensePhoto] = []
    @State private var isUploading = false
    #if os(iOS)
    @State private var inputImage: UIImage?
    #else
    @State private var inputImageData: Data?
    #endif
    
    private var isEditing: Bool { expense != nil }
    
    private var amountInCents: Int {
        CurrencyFormatting.cents(from: amountText) ?? 0
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Dettagli") {
                    TextField("Descrizione *", text: $description)
                    
                    HStack {
                        Text("€")
                            .foregroundStyle(.secondary)
                        TextField("Importo *", text: $amountText)
                            .decimalKeyboard()
                    }
                    
                    DatePicker("Data", selection: $date, displayedComponents: .date)
                }
                
                if !salonManager.salons.isEmpty {
                    Section("Sede") {
                        Picker("Sede", selection: $selectedSalonId) {
                            Text("Generale / Nessuna").tag(nil as UUID?)
                            ForEach(salonManager.salons) { salon in
                                Text(salon.name + (salon.isDefault ? " (Predefinita)" : "")).tag(salon.id as UUID?)
                            }
                        }
                    }
                }
                
                Section("Categoria") {
                    Picker("Categoria", selection: $category) {
                        ForEach(ExpenseCategory.allCases) { cat in
                            Label(cat.displayName, systemImage: cat.iconName).tag(cat)
                        }
                    }
                }
                
                Section("Pagamento") {
                    Picker("Metodo", selection: $paymentMethod) {
                        ForEach(PaymentMethod.allCases) { method in
                            Label(method.displayName, systemImage: method.iconName).tag(method)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                
                Section {
                    Toggle("Spesa Ricorrente Mensile", isOn: $isRecurring)
                }
                
                // Receipt photos (single horizontal ScrollView — no nested ScrollViews)
                Section("Ricevuta") {
                    if !existingPhotos.isEmpty || !pendingImages.isEmpty || isUploading {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                if isUploading {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 8)
                                            .fill(Color.gray.opacity(0.1))
                                            .frame(width: 80, height: 80)
                                        ProgressView()
                                    }
                                }
                                
                                // Pending images
                                ForEach(pendingImages.indices, id: \.self) { index in
                                    ZStack(alignment: .topTrailing) {
                                        #if os(iOS)
                                        if let uiImage = UIImage(data: pendingImages[index]) {
                                            Image(uiImage: uiImage)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(width: 80, height: 80)
                                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                        }
                                        #elseif os(macOS)
                                        if let nsImage = NSImage(data: pendingImages[index]) {
                                            Image(nsImage: nsImage)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(width: 80, height: 80)
                                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                        }
                                        #endif
                                        
                                        Button {
                                            pendingImages.remove(at: index)
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .font(.caption)
                                                .foregroundStyle(.white, .red)
                                                .frame(minWidth: 44, minHeight: 44)
                                                .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel("Rimuovi ricevuta in sospeso")
                                        .offset(x: 10, y: -10)
                                    }
                                }
                                
                                // Existing remote photos inline in the same HStack
                                ForEach(existingPhotos) { photo in
                                    ZStack(alignment: .topTrailing) {
                                        KFImage(URL(string: photo.thumbnailUrl))
                                            .placeholder {
                                                ProgressView()
                                                    .frame(width: 80, height: 80)
                                            }
                                            .resizable()
                                            .scaledToFill()
                                            .frame(width: 80, height: 80)
                                            .clipShape(RoundedRectangle(cornerRadius: 8))
                                        
                                        Button {
                                            Haptics.play(.medium)
                                            deleteExistingPhoto(photo)
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .font(.caption)
                                                .foregroundStyle(.white, .red)
                                                .frame(minWidth: 44, minHeight: 44)
                                                .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel("Elimina foto ricevuta")
                                        .offset(x: 10, y: -10)
                                    }
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    
                    Button {
                        showSourcePicker = true
                    } label: {
                        Label("Aggiungi Foto Ricevuta", systemImage: "camera")
                    }
                }
                
                Section("Note") {
                    TextEditor(text: $notes)
                        .frame(minHeight: 60)
                }
            }
            .navigationTitle(isEditing ? "Modifica Spesa" : "Nuova Spesa")
            .inlineNavigationTitle()
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEditing ? "Salva" : "Crea") {
                        Task { await save() }
                    }
                    .disabled(description.isEmpty || amountInCents <= 0 || isSaving)
                }
            }
            #if os(iOS)
            .photoSourcePicker(
                showSourcePicker: $showSourcePicker,
                showGallery: $showGallery,
                showCamera: $showCamera,
                selectedImage: $inputImage
            )
            .onChange(of: inputImage) {
                guard let image = inputImage,
                      let data = image.jpegData(compressionQuality: 0.8) else { return }
                pendingImages.append(data)
                inputImage = nil
            }
            #else
            .photoSourcePicker(
                showSourcePicker: $showSourcePicker,
                showGallery: $showGallery,
                showCamera: $showCamera,
                selectedImageData: $inputImageData
            )
            .onChange(of: inputImageData) {
                guard let data = inputImageData else { return }
                pendingImages.append(data)
                inputImageData = nil
            }
            #endif
            .onAppear {
                if let expense {
                    description = expense.description
                    amountText = CurrencyFormatting.editableInput(fromCents: expense.amount)
                    category = expense.category
                    paymentMethod = expense.paymentMethod
                    isRecurring = expense.isRecurring
                    notes = expense.notes ?? ""
                    existingPhotos = expense.photos ?? []
                    selectedSalonId = expense.salonId
                    
                    if let d = DateFormatter.iso8601DateOnly.date(from: expense.date) {
                        date = d
                    }
                } else {
                    selectedSalonId = salonManager.selectedSalonId ?? salonManager.defaultSalon?.id
                }
            }
            .interactiveDismissDisabled(isSaving)
            .alert("Errore", isPresented: $showError) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(errorMessage ?? "Si è verificato un errore durante il salvataggio.")
            }
        }
    }
    
    private func save() async {
        isSaving = true
        defer {
            isUploading = false
            isSaving = false
        }
        
        let newExpense = Expense(
            id: expense?.id,
            salonId: selectedSalonId,
            description: description.trimmingCharacters(in: .whitespaces),
            amount: amountInCents,
            category: category,
            paymentMethod: paymentMethod,
            date: DateFormatter.iso8601DateOnly.string(from: date),
            isRecurring: isRecurring,
            notes: notes.isEmpty ? nil : notes
        )
        
        do {
            let savedExpense: Expense
            if let id = expense?.id {
                savedExpense = try await APIClient.shared.updateExpense(id: id, newExpense)
            } else {
                savedExpense = try await APIClient.shared.createExpense(newExpense)
            }
            
            var finalExpense = savedExpense
            var uploadedPhotos = existingPhotos
            if let expenseId = savedExpense.id, !pendingImages.isEmpty {
                isUploading = true
                for imageData in pendingImages {
                    let uploaded = try await APIClient.shared.uploadExpensePhoto(expenseId: expenseId, image: imageData)
                    uploadedPhotos.append(uploaded)
                }
                pendingImages = []
            }
            finalExpense.photos = uploadedPhotos
            
            Haptics.play(.success)
            onSavedExpense?(finalExpense)
            onSave()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
            showError = true
            Haptics.play(.error)
        }
    }
    
    private func deleteExistingPhoto(_ photo: ExpensePhoto) {
        Task {
            do {
                try await APIClient.shared.deleteExpensePhoto(id: photo.id)
                existingPhotos.removeAll { $0.id == photo.id }
            } catch {
                errorMessage = error.localizedDescription
                showError = true
            }
        }
    }
}
