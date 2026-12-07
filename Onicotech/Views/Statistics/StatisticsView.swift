import SwiftUI
import Charts

struct StatisticsView: View {
    @EnvironmentObject var salonManager: SalonManager
    @Environment(\.navigationRouter) private var router
    @State private var viewModel = StatisticsViewModel()
    @State private var clientViewModel = ClientViewModel()
    @State private var selectedMonthName: String? = nil
    
    private func selectedRevenueItem(in revenue: [MonthlyRevenue]) -> MonthlyRevenue? {
        guard let selectedMonthName else { return nil }
        return revenue.first(where: { $0.monthName == selectedMonthName })
    }
    
    private func resolveClient(id: UUID?, firstName: String, lastName: String) -> Client {
        if let id, let existing = clientViewModel.clients.first(where: { $0.id == id }) {
            return existing
        }
        return Client(id: id, firstName: firstName, lastName: lastName)
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                if viewModel.isLoading {
                    StatisticsSkeletonView()
                } else if let stats = viewModel.stats, !stats.isEmpty {
                    // Revenue Chart with interactive tooltip & € Y-axis
                    if let revenue = stats.monthlyRevenue, !revenue.isEmpty {
                        ChartCard(title: "Andamento Fatturato (12 Mesi)") {
                            VStack(alignment: .leading, spacing: 10) {
                                if let selected = selectedRevenueItem(in: revenue) {
                                    HStack {
                                        Text(selected.monthName.capitalized)
                                            .font(.subheadline.weight(.semibold))
                                        Spacer()
                                        Text(CurrencyFormatting.euros(fromCents: Int(selected.revenue.rounded())))
                                            .font(.headline.weight(.bold))
                                            .foregroundStyle(.green)
                                            .monospacedDigit()
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Color.green.opacity(0.1))
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                } else {
                                    Text("Tocca o trascina una barra per leggere il dettaglio del mese")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                
                                Chart(revenue) { item in
                                    BarMark(
                                        x: .value("Mese", item.monthName),
                                        y: .value("Fatturato", item.revenue / 100.0)
                                    )
                                    .foregroundStyle(
                                        selectedMonthName == nil || selectedMonthName == item.monthName
                                            ? Color.green.gradient
                                            : Color.green.opacity(0.35).gradient
                                    )
                                    .cornerRadius(4)
                                }
                                .chartXSelection(value: $selectedMonthName)
                                .chartYAxis {
                                    AxisMarks(position: .leading) { value in
                                        AxisGridLine()
                                        AxisValueLabel {
                                            if let euros = value.as(Double.self) {
                                                Text(CurrencyFormatting.wholeEuros(fromCents: Int((euros * 100).rounded())))
                                                    .font(.caption2)
                                            }
                                        }
                                    }
                                }
                                .frame(height: 220)
                            }
                        }
                    }
                    
                    // Top Services
                    if let services = stats.topServices, !services.isEmpty {
                        ChartCard(title: "Top Servizi") {
                            Chart(services) { service in
                                SectorMark(
                                    angle: .value("Utilizzo", service.usageCount),
                                    innerRadius: .ratio(0.6),
                                    angularInset: 1.5
                                )
                                .cornerRadius(5)
                                .foregroundStyle(by: .value("Nome", service.name))
                            }
                            .frame(height: 200)
                        }
                    }
                    
                    // Top Spenders (tappable -> ClientDetailView)
                    if let spenders = stats.topSpenders, !spenders.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Top Clienti")
                                .font(.headline)
                                .padding(.horizontal)
                            
                            ForEach(spenders) { spender in
                                NavigationLink(destination: ClientDetailView(
                                    client: resolveClient(id: spender.id, firstName: spender.firstName, lastName: spender.lastName),
                                    clientViewModel: clientViewModel
                                )) {
                                    HStack {
                                        Text(spender.fullName)
                                            .fontWeight(.medium)
                                            .foregroundStyle(.primary)
                                        Spacer()
                                        Text(spender.formattedSpend)
                                            .fontWeight(.bold)
                                            .foregroundStyle(.green)
                                            .monospacedDigit()
                                        Image(systemName: "chevron.right")
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                            .accessibilityHidden(true)
                                    }
                                    .padding()
                                    .background(Color.secondaryGroupedBackgroundCompat)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .stroke(Color.cardBorderHairline, lineWidth: 1)
                                    )
                                    .padding(.horizontal)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    
                    // Flop Spenders (tappable -> ClientDetailView)
                    if let flops = stats.flopSpenders, !flops.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Clienti Meno Spendenti")
                                .font(.headline)
                                .padding(.horizontal)
                            
                            ForEach(flops) { spender in
                                NavigationLink(destination: ClientDetailView(
                                    client: resolveClient(id: spender.id, firstName: spender.firstName, lastName: spender.lastName),
                                    clientViewModel: clientViewModel
                                )) {
                                    HStack {
                                        Text(spender.fullName)
                                            .fontWeight(.medium)
                                            .foregroundStyle(.primary)
                                        Spacer()
                                        Text(spender.formattedSpend)
                                            .fontWeight(.bold)
                                            .foregroundStyle(.orange)
                                            .monospacedDigit()
                                        Image(systemName: "chevron.right")
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                            .accessibilityHidden(true)
                                    }
                                    .padding()
                                    .background(Color.secondaryGroupedBackgroundCompat)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .stroke(Color.cardBorderHairline, lineWidth: 1)
                                    )
                                    .padding(.horizontal)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    
                    // Flop Services (Meno Richiesti)
                    if let flopServices = stats.flopServices, !flopServices.isEmpty {
                        ChartCard(title: "Servizi Meno Richiesti") {
                            Chart(flopServices) { service in
                                BarMark(
                                    x: .value("Utilizzo", service.usageCount),
                                    y: .value("Servizio", service.name)
                                )
                                .foregroundStyle(.orange.gradient)
                            }
                            .frame(height: 200)
                        }
                    }
                    
                    // Unreliable Clients (tappable -> ClientDetailView)
                    if let unreliable = stats.unreliableClients, !unreliable.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("Clienti \"Indecisi\"")
                                    .font(.headline)
                                Spacer()
                                Text("Cancellazioni/Riprogramm.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal)
                            
                            ForEach(unreliable) { client in
                                NavigationLink(destination: ClientDetailView(
                                    client: resolveClient(id: client.id, firstName: client.firstName, lastName: client.lastName),
                                    clientViewModel: clientViewModel
                                )) {
                                    HStack {
                                        Text(client.fullName)
                                            .fontWeight(.medium)
                                            .foregroundStyle(.primary)
                                        Spacer()
                                        Text("\(client.count)")
                                            .fontWeight(.bold)
                                            .foregroundStyle(.red)
                                            .frame(width: 30, height: 30)
                                            .background(Color.red.opacity(0.1))
                                            .clipShape(Circle())
                                        Image(systemName: "chevron.right")
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                            .accessibilityHidden(true)
                                    }
                                    .padding()
                                    .background(Color.secondaryGroupedBackgroundCompat)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .stroke(Color.cardBorderHairline, lineWidth: 1)
                                    )
                                    .padding(.horizontal)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                } else {
                    ContentUnavailableView(
                        "Nessun dato statistico",
                        systemImage: "chart.bar.xaxis",
                        description: Text("Non ci sono ancora dati sufficienti per generare l'analisi del periodo.")
                    )
                    .padding()
                }
            }
            .padding(.vertical)
        }
        .navigationTitle("Statistiche Avanzate")
        .inlineNavigationTitle()
        .toolbar {
            ToolbarItem(placement: .automatic) {
                SalonPickerMenu {
                    Haptics.play(.selection)
                    Task {
                        await viewModel.loadStats(salonId: salonManager.selectedSalonId)
                    }
                }
            }
        }
        .background(Color.groupedBackgroundCompat)
        .onChange(of: salonManager.selectedSalon) {
            Task {
                await viewModel.loadStats(salonId: salonManager.selectedSalonId)
            }
        }
        .onChange(of: router?.refreshTick ?? 0) { _, _ in
            Task {
                await viewModel.loadStats(salonId: salonManager.selectedSalonId)
            }
        }
        .task {
            await viewModel.loadStats(salonId: salonManager.selectedSalonId)
            if clientViewModel.clients.isEmpty {
                await clientViewModel.loadClients()
            }
        }
        .refreshable {
            Haptics.play(.light)
            await viewModel.loadStats(salonId: salonManager.selectedSalonId)
            Haptics.play(.success)
        }
        .alert("Errore", isPresented: $viewModel.showError) {
            Button("Riprova") {
                Task { await viewModel.loadStats(salonId: salonManager.selectedSalonId) }
            }
            Button("OK", role: .cancel) { }
        } message: {
            Text(viewModel.errorMessage ?? "Errore sconosciuto")
        }
    }
}

struct ChartCard<Content: View>: View {
    let title: String
    let content: Content
    
    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(.headline)
            
            content
        }
        .padding()
        .background(Color.secondaryGroupedBackgroundCompat)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.cardBorderHairline, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
        .padding(.horizontal)
    }
}
