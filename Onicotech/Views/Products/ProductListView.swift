import SwiftUI

struct ProductListView: View {
    @StateObject private var viewModel = ProductViewModel()
    @EnvironmentObject var salonManager: SalonManager
    @Environment(\.commandPaletteState) private var commandPaletteState
    @Environment(\.navigationRouter) private var router
    
    @State private var selectedTab = 0 // 0: Catalogo & Giacenze, 1: Vendite al Banco
    @State private var showingAddProductSheet = false
    @State private var productToEdit: Product?
    @State private var productForStockAdjust: Product?
    @State private var showingSaleSheet = false
    @State private var productToDelete: Product?
    @State private var showingDeleteProductAlert = false
    @State private var saleToDelete: ProductSale?
    @State private var showingDeleteSaleAlert = false
    
    var activeSalonId: UUID? {
        salonManager.selectedSalonId
    }
    
    // KPIs
    var totalPieces: Int {
        viewModel.products.reduce(0) { $0 + $1.stock(for: activeSalonId) }
    }
    
    var lowStockCount: Int {
        viewModel.products.filter { $0.stock(for: activeSalonId) <= $0.minStockAlert }.count
    }
    
    var totalSalesRevenueCents: Int {
        viewModel.sales.reduce(0) { $0 + $1.totalPrice }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // Segmented Picker
            Picker("Sezione", selection: $selectedTab) {
                Text("Catalogo & Scorte").tag(0)
                Text("Vendite al Banco").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.top, 8)
            .padding(.bottom, 6)
            .onChange(of: selectedTab) {
                Haptics.play(.selection)
            }
            
            if selectedTab == 0 {
                catalogView
            } else {
                salesView
            }
        }
        .navigationTitle("Prodotti & Magazzino")
        .searchable(text: $viewModel.searchText, prompt: "Cerca per nome, marca o barcode...")
        .toolbar {
            ToolbarItem(placement: .automatic) {
                SalonPickerMenu {
                    Haptics.play(.selection)
                    Task { await loadData() }
                }
            }
            ToolbarItemGroup(placement: .primaryAction) {
                if selectedTab == 0 {
                    Button {
                        Haptics.play(.light)
                        showingAddProductSheet = true
                    } label: {
                        Label("Nuovo Prodotto", systemImage: "plus")
                    }
                    .accessibilityLabel("Nuovo prodotto")
                } else {
                    Button {
                        Haptics.play(.light)
                        showingSaleSheet = true
                    } label: {
                        Label("Nuova Vendita", systemImage: "cart.badge.plus")
                    }
                    .accessibilityLabel("Nuova vendita al banco")
                }
            }
        }
        .sheet(isPresented: $showingAddProductSheet) {
            ProductFormView(viewModel: viewModel)
        }
        .sheet(item: $productToEdit) { product in
            ProductFormView(viewModel: viewModel, productToEdit: product)
        }
        .sheet(item: $productForStockAdjust) { product in
            ProductStockAdjustSheet(
                viewModel: viewModel,
                product: product,
                defaultSalonId: activeSalonId
            )
        }
        .sheet(isPresented: $showingSaleSheet) {
            ProductSaleFormView(
                viewModel: viewModel,
                defaultSalonId: activeSalonId
            )
        }
        .alert("Eliminare il prodotto?", isPresented: $showingDeleteProductAlert) {
            Button("Annulla", role: .cancel) { }
            Button("Elimina", role: .destructive) {
                if let p = productToDelete {
                    Task {
                        let ok = await viewModel.deleteProduct(id: p.id)
                        if ok { Haptics.play(.warning) }
                    }
                }
            }
        } message: {
            if let p = productToDelete {
                Text("Vuoi davvero eliminare \"\(p.name)\"? L'operazione rimuoverà anche lo storico delle giacenze.")
            }
        }
        .alert("Stornare la vendita?", isPresented: $showingDeleteSaleAlert) {
            Button("Annulla", role: .cancel) { }
            Button("Storna Vendita", role: .destructive) {
                if let s = saleToDelete {
                    Task {
                        let ok = await viewModel.deleteSale(id: s.id, salonId: activeSalonId)
                        if ok { Haptics.play(.warning) }
                    }
                }
            }
        } message: {
            if let s = saleToDelete {
                Text("Vuoi stornare la vendita di \(s.formattedTotalPrice)? La giacenza dei prodotti verrà ripristinata in magazzino.")
            }
        }
        .alert("Errore", isPresented: $viewModel.showError) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(viewModel.errorMessage ?? "Si è verificato un errore imprevisto.")
        }
        .task(id: activeSalonId) {
            if let pending = router?.pendingProductSearch, !pending.isEmpty {
                viewModel.searchText = pending
                router?.pendingProductSearch = nil
            }
            await loadData()
        }
        .onChange(of: router?.refreshTick ?? 0) { _, _ in
            Task { await loadData() }
        }
        .onChange(of: router?.pendingProductSearch) { _, newValue in
            if let pending = newValue, !pending.isEmpty {
                selectedTab = 0
                viewModel.searchText = pending
                router?.pendingProductSearch = nil
            }
        }
        .refreshable {
            Haptics.play(.light)
            await loadData()
            Haptics.play(.success)
        }
    }
    
    // MARK: - Catalog Tab
    private var catalogView: some View {
        VStack(spacing: 0) {
            // KPI Summary Row
            HStack(spacing: 12) {
                kpiCard(
                    title: "Referenze",
                    value: "\(viewModel.products.count)",
                    icon: "shippingbox.fill",
                    color: .blue
                )
                kpiCard(
                    title: "Pezzi Disp.",
                    value: "\(totalPieces) pz",
                    icon: "archivebox.fill",
                    color: .green
                )
                kpiCard(
                    title: "Sottoscorta",
                    value: "\(lowStockCount)",
                    icon: "exclamationmark.triangle.fill",
                    color: lowStockCount > 0 ? .orange : .secondary
                )
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            
            // Category Filter
            categoryFilterScroll
            
            List {
                ForEach(viewModel.filteredProducts) { product in
                    ProductRowView(
                        product: product,
                        activeSalonId: activeSalonId,
                        onEdit: {
                            productToEdit = product
                        },
                        onAdjustStock: {
                            productForStockAdjust = product
                        }
                    )
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            productToDelete = product
                            showingDeleteProductAlert = true
                        } label: {
                            Label("Elimina", systemImage: "trash")
                        }
                        
                        Button {
                            productToEdit = product
                        } label: {
                            Label("Modifica", systemImage: "pencil")
                        }
                        .tint(.blue)
                    }
                    .swipeActions(edge: .leading, allowsFullSwipe: false) {
                        Button {
                            productForStockAdjust = product
                        } label: {
                            Label("Giacenza", systemImage: "slider.horizontal.2.square")
                        }
                        .tint(.orange)
                    }
                    .contextMenu {
                        Button {
                            productToEdit = product
                        } label: {
                            Label("Modifica Prodotto", systemImage: "pencil")
                        }
                        
                        Button {
                            productForStockAdjust = product
                        } label: {
                            Label("Aggiorna Giacenza", systemImage: "slider.horizontal.2.square")
                        }
                        
                        Divider()
                        
                        Button(role: .destructive) {
                            productToDelete = product
                            showingDeleteProductAlert = true
                        } label: {
                            Label("Elimina Prodotto", systemImage: "trash")
                        }
                    }
                }
            }
            .overlay {
                if viewModel.isLoading && viewModel.products.isEmpty {
                    ProgressView("Caricamento catalogo...")
                } else if viewModel.products.isEmpty {
                    ContentUnavailableView(
                        "Nessun prodotto",
                        systemImage: "tray",
                        description: Text("Aggiungi nuovi prodotti toccando +")
                    )
                } else if viewModel.filteredProducts.isEmpty {
                    if !viewModel.searchText.isEmpty {
                        ContentUnavailableView.search(text: viewModel.searchText)
                    } else {
                        ContentUnavailableView(
                            "Nessun prodotto trovato",
                            systemImage: "tray",
                            description: Text("Nessun prodotto corrisponde alla categoria selezionata.")
                        )
                    }
                }
            }
        }
    }
    
    // MARK: - Sales Tab
    private var salesView: some View {
        VStack(spacing: 0) {
            // KPI Banner for Sales
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Totale Vendite Banco")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(CurrencyFormatting.euros(fromCents: totalSalesRevenueCents))
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.primary)
                }
                Spacer()
                Button {
                    showingSaleSheet = true
                } label: {
                    Label("Vendi al Banco", systemImage: "plus.circle.fill")
                }
                .buttonStyle(.borderedProminent)
            }
            .padding()
            .background(Color.secondary.opacity(0.08))
            
            List {
                ForEach(viewModel.sales) { sale in
                    ProductSaleRowView(sale: sale)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                saleToDelete = sale
                                showingDeleteSaleAlert = true
                            } label: {
                                Label("Storna", systemImage: "arrow.uturn.backward")
                            }
                        }
                        .contextMenu {
                            Button(role: .destructive) {
                                saleToDelete = sale
                                showingDeleteSaleAlert = true
                            } label: {
                                Label("Storna Vendita", systemImage: "arrow.uturn.backward")
                            }
                        }
                }
            }
            .overlay {
                if viewModel.isLoading && viewModel.sales.isEmpty {
                    ProgressView("Caricamento vendite...")
                } else if viewModel.sales.isEmpty {
                    ContentUnavailableView(
                        "Nessuna vendita registrata",
                        systemImage: "cart",
                        description: Text("Registra una vendita rapida al banco toccando \"Vendi al Banco\".")
                    )
                }
            }
        }
    }
    
    // MARK: - Helper Views
    private var categoryFilterScroll: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                categoryChip(title: "Tutte", isSelected: viewModel.selectedCategory == nil || viewModel.selectedCategory == "Tutte") {
                    viewModel.selectedCategory = nil
                }
                
                ForEach(productCategories, id: \.self) { cat in
                    categoryChip(title: cat, isSelected: viewModel.selectedCategory == cat) {
                        viewModel.selectedCategory = cat
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 6)
        }
    }
    
    private func categoryChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(isSelected ? .bold : .regular))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(minHeight: 36)
                .background(isSelected ? Color.accentColor : Color.secondary.opacity(0.12))
                .foregroundStyle(isSelected ? .white : .primary)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
    
    private func kpiCard(title: String, value: String, icon: String, color: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(color)
                .font(.title3)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.callout.weight(.bold))
                    .foregroundStyle(.primary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title): \(value)")
    }
    
    private func loadData() async {
        await viewModel.loadProducts(salonId: activeSalonId)
        await viewModel.loadSales(salonId: activeSalonId)
        commandPaletteState?.updateProducts(viewModel.products)
    }
}

// MARK: - Product Row View
struct ProductRowView: View {
    let product: Product
    let activeSalonId: UUID?
    let onEdit: () -> Void
    let onAdjustStock: () -> Void
    
    var stockCount: Int {
        product.stock(for: activeSalonId)
    }
    
    var isLowStock: Bool {
        stockCount <= product.minStockAlert
    }
    
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Button(action: onEdit) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(product.name)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.primary)
                        if !product.active {
                            Text("Inattivo")
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.secondary.opacity(0.2))
                                .clipShape(Capsule())
                        }
                    }
                    
                    HStack(spacing: 8) {
                        Text(product.category)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        
                        if let brand = product.brand, !brand.isEmpty {
                            Text("• \(brand)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    
                    HStack(spacing: 8) {
                        Text(product.formattedPrice)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                        
                        if let margin = product.marginPercent {
                            Text(String(format: "Margine %.0f%%", margin))
                                .font(.caption2)
                                .foregroundStyle(margin > 40 ? .green : .blue)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(product.name), \(product.formattedPrice), \(stockCount) pezzi disponibili")
            .accessibilityHint("Tocca per modificare il prodotto")
            
            // Stock badge & quick button
            Button(action: onAdjustStock) {
                VStack(spacing: 2) {
                    Text("\(stockCount)")
                        .font(.headline.weight(.bold))
                        .monospacedDigit()
                    Text("pz")
                        .font(.caption2)
                }
                .frame(minWidth: 44, minHeight: 44)
                .padding(.horizontal, 6)
                .background(isLowStock ? Color.orange.opacity(0.15) : Color.green.opacity(0.12))
                .foregroundStyle(isLowStock ? Color.orange : Color.green)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(isLowStock ? Color.orange.opacity(0.5) : Color.clear, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Giacenza \(stockCount) pezzi\(isLowStock ? ", sottoscorta" : "")")
            .accessibilityHint("Tocca per aggiornare la giacenza")
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Product Sale Row View
struct ProductSaleRowView: View {
    let sale: ProductSale
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(sale.clientName ?? "Cliente al banco")
                            .font(.body.weight(.semibold))
                        
                        Text(sale.paymentMethodDisplay)
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.blue.opacity(0.12))
                            .foregroundStyle(.blue)
                            .clipShape(Capsule())
                    }
                    
                    Text("\(sale.salonName) • \(DateFormatting.italianDate(from: sale.date))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                
                Spacer()
                
                Text(sale.formattedTotalPrice)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.green)
            }
            
            // Items summary
            VStack(alignment: .leading, spacing: 2) {
                ForEach(sale.items) { item in
                    HStack {
                        Text("• \(item.quantity)x \(item.productName)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(item.formattedSubtotal)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.top, 2)
            
            if let notes = sale.notes, !notes.isEmpty {
                Text(notes)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .italic()
            }
        }
        .padding(.vertical, 4)
    }
}
