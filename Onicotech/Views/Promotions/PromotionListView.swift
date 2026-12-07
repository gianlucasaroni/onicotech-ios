import SwiftUI

struct PromotionListView: View {
    @EnvironmentObject var salonManager: SalonManager
    @Environment(\.commandPaletteState) private var commandPaletteState
    @Environment(\.navigationRouter) private var router
    @StateObject private var viewModel = PromotionViewModel()
    @State private var showingAddSheet = false
    @State private var promotionToEdit: Promotion?
    @State private var showingDeleteAlert = false
    @State private var promoToDelete: Promotion?
    
    var body: some View {
        Group {
            if viewModel.isLoading && viewModel.promotions.isEmpty {
                ProgressView("Caricamento promozioni...")
            } else if viewModel.promotions.isEmpty {
                ContentUnavailableView(
                    "Nessuna promozione",
                    systemImage: "tag.slash",
                    description: Text("Crea la tua prima promozione toccando +")
                )
            } else {
                List {
                    ForEach(viewModel.promotions) { promo in
                        Button {
                            Haptics.play(.light)
                            promotionToEdit = promo
                        } label: {
                            PromotionRowView(promotion: promo)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                Haptics.play(.warning)
                                promoToDelete = promo
                                showingDeleteAlert = true
                            } label: {
                                Label("Elimina", systemImage: "trash")
                            }
                        }
                        .contextMenu {
                            Button {
                                promotionToEdit = promo
                            } label: {
                                Label("Modifica Promozione", systemImage: "pencil")
                            }
                            
                            Divider()
                            
                            Button(role: .destructive) {
                                promoToDelete = promo
                                showingDeleteAlert = true
                            } label: {
                                Label("Elimina", systemImage: "trash")
                            }
                        }
                    }
                }
                .refreshable {
                    Haptics.play(.light)
                    await viewModel.loadPromotions(salonId: salonManager.selectedSalonId)
                    Haptics.play(.success)
                }
            }
        }
        .navigationTitle("Promozioni")
        .inlineNavigationTitle()
        .toolbar {
            ToolbarItem(placement: .automatic) {
                SalonPickerMenu {
                    Haptics.play(.selection)
                    Task { await viewModel.loadPromotions(salonId: salonManager.selectedSalonId) }
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Haptics.play(.light)
                    showingAddSheet = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Nuova promozione")
            }
        }
        .sheet(isPresented: $showingAddSheet) {
            PromotionFormView(viewModel: viewModel)
        }
        .sheet(item: $promotionToEdit) { promo in
            PromotionFormView(viewModel: viewModel, promotionToEdit: promo)
        }
        .alert("Elimina Promozione", isPresented: $showingDeleteAlert) {
            Button("Annulla", role: .cancel) { }
            Button("Elimina", role: .destructive) {
                if let promo = promoToDelete {
                    Task {
                        let ok = await viewModel.deletePromotion(id: promo.id)
                        if ok { Haptics.play(.warning) }
                    }
                }
            }
        } message: {
            if let promo = promoToDelete {
                Text("Vuoi eliminare definitivamente \"\(promo.name)\"? Questa azione non può essere annullata.")
            }
        }
        .alert("Errore", isPresented: $viewModel.showError) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(viewModel.errorMessage ?? "Si è verificato un errore imprevisto.")
        }
        .onChange(of: salonManager.selectedSalon) { _, _ in
            Task { await viewModel.loadPromotions(salonId: salonManager.selectedSalonId) }
        }
        .onChange(of: router?.refreshTick ?? 0) { _, _ in
            Task { await viewModel.loadPromotions(salonId: salonManager.selectedSalonId) }
        }
        .task {
            await viewModel.loadPromotions(salonId: salonManager.selectedSalonId)
            commandPaletteState?.updatePromotions(viewModel.promotions)
        }
    }
}

struct PromotionRowView: View {
    let promotion: Promotion
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(promotion.name)
                    .font(.headline)
                    .foregroundStyle(.primary)
                if let salon = promotion.salon {
                    SalonBadge(name: salon.name, isDefault: salon.isDefault)
                }
                Spacer()
                if !promotion.active {
                    Text("INATTIVA")
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.gray.opacity(0.2))
                        .clipShape(Capsule())
                }
                Text(String(format: "-%.0f%%", promotion.discountPercent))
                    .font(.headline)
                    .foregroundStyle(.green)
            }
            
            if let desc = promotion.description, !desc.isEmpty {
                Text(desc)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            
            HStack {
                if let start = promotion.startDate {
                    Text("Dal: \(DateFormatting.italianDate(from: start))")
                }
                if let end = promotion.endDate {
                    Text("Al: \(DateFormatting.italianDate(from: end))")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .opacity(promotion.active ? 1.0 : 0.6)
    }
}
