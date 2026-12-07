import SwiftUI
import WidgetKit

private struct Entry: TimelineEntry {
    let date: Date
    let next: Date?
    let hasSchedule: Bool
}

private struct ScheduleProvider: TimelineProvider {
    func placeholder(in context: Context) -> Entry {
        let now = Date()
        return Entry(date: now, next: now.addingTimeInterval(1800), hasSchedule: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entries(at: Date())[0])
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        // The host requests a reload on every schedule or authentication change.
        completion(Timeline(entries: entries(at: Date()), policy: .never))
    }

    private func entries(at now: Date) -> [Entry] {
        guard let schedule = AppointmentSchedule.read(), schedule.expires > now else {
            return [Entry(date: now, next: nil, hasSchedule: false)]
        }
        let starts = schedule.starts.filter { $0 > now }.sorted()
        var entries = [Entry(date: now, next: starts.first, hasSchedule: true)]
        for (index, start) in starts.enumerated() where start < schedule.expires {
            entries.append(Entry(date: start, next: starts.dropFirst(index + 1).first, hasSchedule: true))
        }
        entries.append(Entry(date: schedule.expires, next: nil, hasSchedule: false))
        return entries
    }
}

private struct NextAppointmentWidgetView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family
    
    var body: some View {
        switch family {
        case .accessoryCircular:
            circularView
        case .accessoryCorner:
            cornerView
        case .accessoryInline:
            inlineView
        default:
            rectangularView
        }
    }
    
    private var rectangularView: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let next = entry.next {
                Label {
                    Text(next, style: .time)
                } icon: {
                    Image(systemName: "calendar")
                }
                .font(.caption.weight(.semibold))
                Text(timerInterval: entry.date...next, countsDown: true)
                    .font(.headline.monospacedDigit())
                    .accessibilityLabel("Tempo al prossimo appuntamento")
            } else {
                Label("Agenda", systemImage: "calendar")
                    .font(.caption.weight(.semibold))
                Text(entry.hasSchedule ? "Nessun altro appuntamento" : "Apri Onicotech")
                    .font(.caption)
            }
        }
        .privacySensitive()
        .containerBackground(.fill.tertiary, for: .widget)
    }
    
    private var circularView: some View {
        ZStack {
            AccessoryWidgetBackground()
            if let next = entry.next {
                VStack(spacing: 1) {
                    Image(systemName: "calendar")
                        .font(.caption2)
                        .widgetAccentable()
                    Text(next, style: .time)
                        .font(.caption.weight(.bold).monospacedDigit())
                        .minimumScaleFactor(0.75)
                        .lineLimit(1)
                }
                .padding(4)
            } else {
                VStack(spacing: 2) {
                    Image(systemName: "calendar.badge.checkmark")
                        .font(.body)
                        .widgetAccentable()
                    Text("Libero")
                        .font(.caption2)
                        .lineLimit(1)
                }
            }
        }
        .privacySensitive()
        .containerBackground(.fill.tertiary, for: .widget)
    }
    
    private var cornerView: some View {
        Group {
            if let next = entry.next {
                Text(next, style: .time)
                    .font(.headline.monospacedDigit())
                    .widgetCurvesContent()
                    .widgetLabel {
                        Text(timerInterval: entry.date...next, countsDown: true)
                    }
            } else {
                Image(systemName: "calendar.badge.checkmark")
                    .font(.title3)
                    .widgetAccentable()
                    .widgetLabel {
                        Text(entry.hasSchedule ? "Libero" : "Onicotech")
                    }
            }
        }
        .privacySensitive()
        .containerBackground(.fill.tertiary, for: .widget)
    }
    
    private var inlineView: some View {
        Group {
            if let next = entry.next {
                Label {
                    Text(next, style: .time)
                } icon: {
                    Image(systemName: "calendar")
                }
            } else {
                Label(entry.hasSchedule ? "Nessun appuntamento" : "Apri Onicotech", systemImage: "calendar")
            }
        }
        .privacySensitive()
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

@main
struct NextAppointmentWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: AppointmentSchedule.widgetKind, provider: ScheduleProvider()) { entry in
            NextAppointmentWidgetView(entry: entry)
        }
        .configurationDisplayName("Prossimo appuntamento")
        .description("Orario e conto alla rovescia del prossimo appuntamento di oggi.")
        .supportedFamilies([
            .accessoryRectangular,
            .accessoryCircular,
            .accessoryCorner,
            .accessoryInline
        ])
    }
}
