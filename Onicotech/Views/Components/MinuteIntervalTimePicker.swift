import SwiftUI

/// Pure SwiftUI cross-platform time picker supporting configurable minute intervals (e.g. 5 minutes).
/// Renders a native-looking compact time pill that expands inline to an hour/minute wheel (iOS)
/// or discrete hour/minute pickers (macOS), avoiding UIKit `UIDatePicker` layout bugs inside `Form`.
struct MinuteIntervalTimePicker: View {
    let title: String
    @Binding var selection: Date
    var minuteInterval: Int = 5

    @State private var isExpanded = false

    private static let displayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    private var step: Int {
        max(1, min(30, minuteInterval))
    }

    private var minuteSteps: [Int] {
        Array(stride(from: 0, to: 60, by: step))
    }

    private var formattedTime: String {
        Self.displayFormatter.string(from: selection)
    }

    private var hourBinding: Binding<Int> {
        Binding(
            get: { Calendar.current.component(.hour, from: selection) },
            set: { newHour in
                var comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: selection)
                comps.hour = newHour
                comps.second = 0
                if let updated = Calendar.current.date(from: comps) {
                    selection = updated
                }
            }
        )
    }

    private var minuteBinding: Binding<Int> {
        Binding(
            get: {
                let raw = Calendar.current.component(.minute, from: selection)
                let snapped = (raw / step) * step
                return min(60 - step, max(0, snapped))
            },
            set: { newMinute in
                var comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: selection)
                comps.minute = newMinute
                comps.second = 0
                if let updated = Calendar.current.date(from: comps) {
                    selection = updated
                }
            }
        )
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(title)
                    .foregroundStyle(.primary)

                Spacer()

                Button {
                    Haptics.play(.selection)
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isExpanded.toggle()
                    }
                } label: {
                    Text(formattedTime)
                        .font(.body.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(isExpanded ? Color.white : Color.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(isExpanded ? Color.accentColor : Color.secondary.opacity(0.14))
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(title): \(formattedTime)")
                .accessibilityHint(isExpanded ? "Tocca per chiudere il selettore orario" : "Tocca per modificare l'orario")
            }

            if isExpanded {
                HStack(spacing: 0) {
                    Picker("Ora", selection: hourBinding) {
                        ForEach(0..<24, id: \.self) { hour in
                            Text(String(format: "%02d", hour))
                                .monospacedDigit()
                                .tag(hour)
                        }
                    }
                    .labelsHidden()
                    #if os(iOS)
                    .pickerStyle(.wheel)
                    #endif
                    .frame(maxWidth: .infinity)
                    .clipped()

                    Text(":")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)

                    Picker("Minuti", selection: minuteBinding) {
                        ForEach(minuteSteps, id: \.self) { minute in
                            Text(String(format: "%02d", minute))
                                .monospacedDigit()
                                .tag(minute)
                        }
                    }
                    .labelsHidden()
                    #if os(iOS)
                    .pickerStyle(.wheel)
                    #endif
                    .frame(maxWidth: .infinity)
                    .clipped()
                }
                #if os(iOS)
                .frame(height: 150)
                #endif
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    /// Parses `"HH:mm"` or `"HH:mm:ss"` into a `Date` on the current day.
    static func parseTimeString(_ value: String) -> Date? {
        let parts = value.split(separator: ":").compactMap { Int($0) }
        guard parts.count >= 2 else { return nil }
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        comps.hour = max(0, min(23, parts[0]))
        comps.minute = max(0, min(59, parts[1]))
        comps.second = 0
        return Calendar.current.date(from: comps)
    }

    /// Rounds a date up to the next multiple of `interval` minutes (e.g. 20:17 -> 20:20 for 5-min step).
    static func roundedUp(_ date: Date, minuteInterval interval: Int = 5) -> Date {
        let step = max(1, min(30, interval))
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let minute = comps.minute ?? 0
        let remainder = minute % step
        let targetMinute = remainder == 0 ? minute : (minute + (step - remainder))

        var baseComps = comps
        baseComps.minute = 0
        baseComps.second = 0
        let base = cal.date(from: baseComps) ?? date
        return cal.date(byAdding: .minute, value: targetMinute, to: base) ?? date
    }
}
