import SwiftUI

struct SalonPickerMenu: View {
    @EnvironmentObject var salonManager: SalonManager
    var showAllOption: Bool = true
    var onSelectionChanged: (() -> Void)? = nil
    
    private var selectedLabel: String {
        salonManager.selectedSalon?.name ?? "Tutte le Sedi"
    }
    
    var body: some View {
        if salonManager.salons.count <= 1 {
            badgeLabel(showChevron: false)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Sede attiva: \(selectedLabel)")
        } else {
            Menu {
                if showAllOption && salonManager.canSelectAllSalons {
                    Button {
                        Haptics.play(.selection)
                        salonManager.selectSalon(nil)
                        onSelectionChanged?()
                    } label: {
                        if salonManager.selectedSalon == nil {
                            Label("Tutte le Sedi", systemImage: "checkmark")
                        } else {
                            Text("Tutte le Sedi")
                        }
                    }
                    
                    Divider()
                }
                
                ForEach(salonManager.salons) { salon in
                    let title = salon.isDefault ? "\(salon.name) (Predefinita)" : salon.name
                    Button {
                        Haptics.play(.selection)
                        salonManager.selectSalon(salon)
                        onSelectionChanged?()
                    } label: {
                        if salonManager.selectedSalon?.id == salon.id {
                            Label(title, systemImage: "checkmark")
                        } else {
                            Text(title)
                        }
                    }
                }
            } label: {
                badgeLabel(showChevron: true)
            }
            .accessibilityLabel("Selettore sede, attuale: \(selectedLabel)")
            .accessibilityHint("Tocca per cambiare la sede attiva")
        }
    }
    
    private func badgeLabel(showChevron: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "building.2.fill")
                .font(.caption)
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            
            Text(selectedLabel)
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(.primary)
                .lineLimit(1)
            
            if salonManager.activeRole == "staff" {
                Text("Staff")
                    .font(.caption2.bold())
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Color.blue.opacity(0.15))
                    .foregroundStyle(.blue)
                    .clipShape(Capsule())
            }
            
            if showChevron {
                Image(systemName: "chevron.down")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.secondary.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
