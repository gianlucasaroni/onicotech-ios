import SwiftUI
import Kingfisher

struct ExpenseDetailView: View {
    @State private var currentExpense: Expense
    var onUpdate: () -> Void
    
    @State private var showEditSheet = false
    @State private var selectedPhoto: ExpensePhoto?
    
    init(expense: Expense, onUpdate: @escaping () -> Void) {
        self._currentExpense = State(initialValue: expense)
        self.onUpdate = onUpdate
    }
    
    var body: some View {
        List {
            // Amount & Date
            Section {
                HStack {
                    Label("Importo", systemImage: "eurosign.circle.fill")
                    Spacer()
                    Text(currentExpense.formattedAmount)
                        .font(.title3)
                        .fontWeight(.bold)
                        .foregroundStyle(.red)
                        .monospacedDigit()
                }
                
                HStack {
                    Label("Data", systemImage: "calendar")
                    Spacer()
                    Text(formattedDate)
                }
            }
            
            // Category & Payment
            Section {
                HStack {
                    Label("Categoria", systemImage: currentExpense.category.iconName)
                    Spacer()
                    Text(currentExpense.category.displayName)
                        .foregroundStyle(.secondary)
                }
                
                HStack {
                    Label("Pagamento", systemImage: currentExpense.paymentMethod.iconName)
                    Spacer()
                    Text(currentExpense.paymentMethod.displayName)
                        .foregroundStyle(.secondary)
                }
                
                if currentExpense.isRecurring {
                    Label("Spesa Ricorrente Mensile", systemImage: "arrow.triangle.2.circlepath")
                        .foregroundStyle(Color.accentColor)
                }
            }
            
            // Photos
            if let photos = currentExpense.photos, !photos.isEmpty {
                Section("Ricevuta") {
                    PhotoHorizontalList(
                        photos: photos,
                        size: 100,
                        onPhotoSelected: { photo in
                            selectedPhoto = photo
                        }
                    )
                }
            }
            
            // Notes
            if let notes = currentExpense.notes, !notes.isEmpty {
                Section("Note") {
                    Text(notes)
                }
            }
        }
        .navigationTitle(currentExpense.description)
        .inlineNavigationTitle()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Modifica") { showEditSheet = true }
            }
        }
        .sheet(isPresented: $showEditSheet) {
            ExpenseFormView(
                expense: currentExpense,
                onSave: onUpdate,
                onSavedExpense: { updated in
                    currentExpense = updated
                }
            )
        }
        #if os(iOS)
        .fullScreenCover(item: $selectedPhoto) { photo in
            FullscreenPhotoViewer(photos: currentExpense.photos ?? [], initialPhoto: photo, title: "Ricevuta")
        }
        #else
        .sheet(item: $selectedPhoto) { photo in
            FullscreenPhotoViewer(photos: currentExpense.photos ?? [], initialPhoto: photo, title: "Ricevuta")
        }
        #endif
    }
    
    private var formattedDate: String {
        DateFormatting.italianDate(from: currentExpense.date)
    }
}
