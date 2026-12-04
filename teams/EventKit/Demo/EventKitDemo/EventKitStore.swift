import SwiftUI
import EventKit

/// Ein gemeinsamer Store: EventKit-Objekte dürfen nicht zwischen Stores wechseln.
@MainActor
@Observable
final class EventKitStore {
    let eventStore = EKEventStore()
    var calendarStatus = EKEventStore.authorizationStatus(for: .event)
    var reminderStatus = EKEventStore.authorizationStatus(for: .reminder)
    var events: [CalendarEntry] = []
    var lastReminder: EKReminder?
    var message: String?
    var isBusy = false

    var canReadEvents: Bool { calendarStatus == .fullAccess }
    var canUseReminders: Bool { reminderStatus == .fullAccess }

    func refresh() {
        calendarStatus = EKEventStore.authorizationStatus(for: .event)
        reminderStatus = EKEventStore.authorizationStatus(for: .reminder)
        guard canReadEvents else {
            events = []
            return
        }
        // Ein begrenztes Zeitfenster ist für EventKit-Abfragen wichtig.
        let start = Calendar.current.startOfDay(for: .now)
        let end = Calendar.current.date(byAdding: .day, value: 7, to: start) ?? start
        let predicate = eventStore.predicateForEvents(withStart: start, end: end, calendars: nil)
        events = eventStore.events(matching: predicate)
            .sorted { $0.startDate < $1.startDate }
            .map { CalendarEntry(event: $0) }
    }

    func requestCalendars() async {
        isBusy = true
        defer { isBusy = false }
        do {
            let granted = try await eventStore.requestFullAccessToEvents()
            if !granted { message = "Kein Kalenderzugriff. Du kannst die Freigabe in den Einstellungen ändern." }
            refresh()
        } catch { message = error.localizedDescription }
    }

    func requestReminders() async {
        isBusy = true
        defer { isBusy = false }
        do {
            let granted = try await eventStore.requestFullAccessToReminders()
            if !granted { message = "Kein Zugriff auf Erinnerungen. Du kannst die Freigabe in den Einstellungen ändern." }
            refresh()
        } catch { message = error.localizedDescription }
    }

    func makeEvent(title: String, start: Date, duration: Int, alarm: Bool) -> EKEvent {
        let event = EKEvent(eventStore: eventStore)
        event.title = title
        event.startDate = start
        event.endDate = start.addingTimeInterval(Double(duration) * 60)
        event.location = "EventKit Live-Demo"
        event.notes = "Mit EventKit erstellt."
        if alarm { event.addAlarm(EKAlarm(relativeOffset: -300)) }
        return event
    }

    func saveEvent(title: String, start: Date, duration: Int, alarm: Bool) {
        guard canReadEvents else { return }
        guard let calendar = eventStore.defaultCalendarForNewEvents,
              calendar.allowsContentModifications else {
            message = "Kein beschreibbarer Standardkalender vorhanden. Bitte zuerst in der Kalender-App einen Kalender einrichten."
            return
        }
        let event = makeEvent(title: title, start: start, duration: duration, alarm: alarm)
        event.calendar = calendar
        do {
            // .thisEvent verändert nur diesen Termin, nicht eine ganze Terminserie.
            try eventStore.save(event, span: .thisEvent, commit: true)
            refresh()
            message = "Termin gespeichert – auch in Apples Kalender-App sichtbar."
        } catch { message = error.localizedDescription }
    }

    func addReminder(title: String) {
        guard canUseReminders else { return }
        guard let calendar = eventStore.defaultCalendarForNewReminders(),
              calendar.allowsContentModifications else {
            message = "Keine beschreibbare Erinnerungsliste vorhanden. Bitte zuerst in der Erinnerungen-App eine Liste einrichten."
            return
        }
        let reminder = EKReminder(eventStore: eventStore)
        reminder.title = title
        reminder.calendar = calendar
        reminder.priority = 1
        do {
            try eventStore.save(reminder, commit: true)
            lastReminder = reminder
            message = "Erinnerung gespeichert – öffne zum Vergleich Apples Erinnerungen-App."
        } catch { message = error.localizedDescription }
    }

    func completeReminder() {
        guard canUseReminders, let reminder = lastReminder else { return }
        let wasCompleted = reminder.isCompleted
        reminder.isCompleted = true
        do {
            try eventStore.save(reminder, commit: true)
            lastReminder = nil
            message = "Erinnerung erledigt."
        } catch {
            reminder.isCompleted = wasCompleted
            message = error.localizedDescription
        }
    }

    static func statusLabel(_ status: EKAuthorizationStatus) -> String {
        switch status {
        case .notDetermined: "Noch nicht angefragt"
        case .restricted: "Eingeschränkt"
        case .denied: "Nicht erlaubt"
        case .fullAccess: "Vollzugriff erlaubt"
        case .writeOnly: "Nur Schreibzugriff"
        default: "Unbekannter Status"
        }
    }
}

/// Unveränderliche Anzeigedaten statt veränderlicher EventKit-Objekte in der Liste.
struct CalendarEntry: Identifiable {
    let id: String
    let title: String
    let start: Date
    let isAllDay: Bool
    let calendar: String

    init(event: EKEvent) {
        id = "\(event.calendarItemIdentifier)-\(event.startDate.timeIntervalSinceReferenceDate)"
        title = event.title ?? "Ohne Titel"
        start = event.startDate
        isAllDay = event.isAllDay
        calendar = event.calendar.title
    }
}
