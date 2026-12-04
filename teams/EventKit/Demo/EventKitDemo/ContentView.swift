import SwiftUI
import EventKit

struct ContentView: View {
    @State private var store = EventKitStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            Tab("Kalender", systemImage: "calendar") {
                CalendarDemoView(store: store)
            }
            Tab("Erinnerungen", systemImage: "checklist") {
                RemindersDemoView(store: store)
            }
        }
        .tint(.indigo)
        .task { store.refresh() }
        .task {
            // Änderungen aus Kalender, Erinnerungen oder EventKitUI neu laden.
            for await _ in NotificationCenter.default.notifications(named: .EKEventStoreChanged) {
                store.refresh()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.refresh() }
        }
        .alert("EventKit", isPresented: Binding(
            get: { store.message != nil },
            set: { if !$0 { store.message = nil } }
        )) {
            Button("OK") { store.message = nil }
        } message: {
            Text(store.message ?? "")
        }
    }
}

private struct CalendarDemoView: View {
    let store: EventKitStore
    @State private var title = "Demo-Termin"
    @State private var start = Date.now.addingTimeInterval(3600)
    @State private var duration = 30
    @State private var alarm = true
    @State private var editor: EditorSession?

    private var cleanTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Neuer Termin") {
                    TextField("Titel", text: $title)
                    DatePicker("Beginn", selection: $start)
                    Picker("Dauer", selection: $duration) {
                        Text("15 Minuten").tag(15)
                        Text("30 Minuten").tag(30)
                        Text("60 Minuten").tag(60)
                    }
                    Toggle("5 Minuten vorher erinnern", isOn: $alarm)
                }
                Section {
                    Button {
                        editor = EditorSession(event: store.makeEvent(
                            title: cleanTitle, start: start, duration: duration, alarm: alarm))
                    } label: {
                        Label("Apple Termin-Editor öffnen", systemImage: "square.and.pencil")
                    }
                    .disabled(cleanTitle.isEmpty)
                } header: {
                    Text("System-Editor")
                }
                Section {
                    LabeledContent("Kalenderzugriff", value: EventKitStore.statusLabel(store.calendarStatus))
                    if store.canReadEvents {
                        Button("Termin direkt speichern", systemImage: "calendar.badge.plus") {
                            store.saveEvent(title: cleanTitle, start: start, duration: duration, alarm: alarm)
                        }
                        .disabled(cleanTitle.isEmpty)
                    } else {
                        Button("Kalenderzugriff erlauben", systemImage: "lock.open") {
                            Task { await store.requestCalendars() }
                        }
                        .disabled(store.isBusy)
                        SettingsLink()
                    }
                } header: {
                    Text("Direkt speichern")
                }
                Section {
                    if !store.canReadEvents {
                        Text("Kalenderzugriff erforderlich.")
                            .foregroundStyle(.secondary)
                    } else if store.events.isEmpty {
                        ContentUnavailableView("Keine Termine", systemImage: "calendar")
                    } else {
                        ForEach(store.events) { entry in
                            CalendarEntryRow(entry: entry)
                        }
                    }
                } header: {
                    Text("Nächste 7 Tage")
                }
            }
            .navigationTitle("EventKit")
            .refreshable { store.refresh() }
            .sheet(item: $editor) { session in
                EventEditor(store: store.eventStore, event: session.event) {
                    editor = nil
                    store.refresh()
                }
                .ignoresSafeArea()
            }
        }
    }
}

private struct CalendarEntryRow: View {
    let entry: CalendarEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(entry.title).font(.headline)
            Text(entry.start, format: .dateTime.weekday().day().month())
                .foregroundStyle(.secondary)
            if entry.isAllDay {
                Text("Ganztägig").font(.subheadline)
            } else {
                Text(entry.start, format: .dateTime.hour().minute()).font(.subheadline)
            }
            Label(entry.calendar, systemImage: "calendar").font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

private struct RemindersDemoView: View {
    let store: EventKitStore
    @State private var title = "EventKit ausprobieren"

    private var cleanTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Zugriff") {
                    LabeledContent("Erinnerungen", value: EventKitStore.statusLabel(store.reminderStatus))
                    if !store.canUseReminders {
                        Button("Erinnerungen erlauben", systemImage: "lock.open") {
                            Task { await store.requestReminders() }
                        }
                        .disabled(store.isBusy)
                        SettingsLink()
                    }
                }
                Section {
                    TextField("Titel der Erinnerung", text: $title)
                    Button("Erinnerung erstellen", systemImage: "plus.circle") {
                        store.addReminder(title: cleanTitle)
                    }
                    .disabled(!store.canUseReminders || cleanTitle.isEmpty)
                } header: {
                    Text("Neue Erinnerung")
                }
                if let reminder = store.lastReminder, store.canUseReminders {
                    Section("Zuletzt erstellt") {
                        Text(reminder.title ?? "Erinnerung")
                        Button("Als erledigt markieren", systemImage: "checkmark.circle") {
                            store.completeReminder()
                        }
                    }
                }
            }
            .navigationTitle("Erinnerungen")
        }
    }
}

private struct SettingsLink: View {
    var body: some View {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            Link("App-Einstellungen öffnen", destination: url)
                .font(.subheadline)
        }
    }
}
