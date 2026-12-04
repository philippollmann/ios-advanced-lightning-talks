# EventKit

**Team:** David Derflinger ([@DerfDa180155](https://github.com/DerfDa180155)), Stefan Kerschbaummayer ([@sfnksbr](https://github.com/sfnksbr)), Robin Martschini ([@Farcino](https://github.com/Farcino))

**Slides:** [slides.pdf](slides.pdf)

## What is it?

EventKit is Apple's framework for accessing calendars, events, and reminders. It lets apps fetch, create, update, and delete this data; the separate EventKitUI framework provides ready-made calendar interfaces, such as an event editor.

## When would you use it?

- Add a booking, lecture, or workout to the user's calendar.
- Show upcoming calendar events in a personal agenda.
- Create reminders for tasks and deadlines.

## What the demo shows

- Create a calendar event with a title, start time, duration, and optional alarm five minutes before it starts.
- Open Apple's built-in event editor through EventKitUI, or save the event directly through EventKit after granting full calendar access.
- List calendar events for the next seven days and compare the saved event with Apple's Calendar app.
- Create a reminder and mark the most recently created reminder as completed. The reminder is also visible in Apple's Reminders app; the demo currently completes reminders rather than deleting them.

## How to run it

1. Open `Demo/EventKitDemo.xcodeproj` on a Mac.
2. Choose an iOS simulator or device compatible with the project's deployment target and press Run. For a physical device, select your own development team under Signing & Capabilities.
3. In the **Kalender** tab, enter the event details and tap **Apple Termin-Editor öffnen** to save through Apple's editor. To save directly and list upcoming events, tap **Kalenderzugriff erlauben** and grant full calendar access.
4. In the **Erinnerungen** tab, tap **Erinnerungen erlauben** and grant reminder access. Enter a title, tap **Erinnerung erstellen**, then use **Als erledigt markieren** to complete it.
5. Open Apple's Calendar or Reminders app to see the saved data. If access was denied, use **App-Einstellungen öffnen** to change the permissions.

**Requirements:** A Mac with Xcode and an iOS SDK and simulator runtime or device compatible with the deployment target. The current project configuration sets `IPHONEOS_DEPLOYMENT_TARGET` to **27.2**; use an Xcode version that supports this target. A simulator is sufficient; no API key is needed. Set up a writable default calendar in Apple's Calendar app and a writable default reminder list in Apple's Reminders app before testing direct creation.

## What was hard?

The main implementation challenges are:

- **Separate permissions:** Calendar events and reminders need separate access requests and usage descriptions. The demo requests full calendar access because it also reads existing events, and handles denied access with a link to the app's settings.
- **Integrating Apple's editor into SwiftUI:** EventKitUI's `EKEventEditViewController` needs a `UIViewControllerRepresentable` wrapper and a coordinator to dismiss the editor and refresh the event list when it closes.
- **Keeping data consistent:** The demo uses one shared `EKEventStore` and reloads events after saves, when the app becomes active, and when `EKEventStoreChanged` signals changes made elsewhere. Creating events or reminders also requires a writable default calendar or reminder list.

## Learn more

- [Apple documentation: EventKit](https://developer.apple.com/documentation/eventkit)
- [Accessing the event store and requesting permissions](https://developer.apple.com/documentation/eventkit/accessing-the-event-store)
- [Apple sample: Accessing Calendar using EventKit and EventKitUI](https://developer.apple.com/documentation/eventkit/accessing-calendar-using-eventkit-and-eventkitui)
- [WWDC23: Discover Calendar and EventKit](https://developer.apple.com/videos/play/wwdc2023/10052/)
