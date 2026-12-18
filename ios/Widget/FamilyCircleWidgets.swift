import SwiftUI
import WidgetKit
import AppIntents

/// iOS 18 Controls (Lock Screen / Control Center / Action button) +
/// Home Screen widget. Controls run without unlock — this is the true
/// emergency button. Lock Screen *widget* buttons are inactive while
/// locked (Apple docs), so they are deliberately NOT the emergency path.
///
/// The extension only encrypts + queues into the shared App Group outbox.
/// The app process owns Bluetooth delivery.
@main
struct FamilyCircleWidgetBundle: WidgetBundle {
    var body: some Widget {
        ImOKControl()
        NeedHelpControl()
        CheckInHomeWidget()
    }
}

// MARK: - Controls (iOS 18+)

struct ImOKControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "dev.koushiksaha.familycircle.control.imok") {
            ControlWidgetButton(action: SendImOKIntent()) {
                Label("I'm OK", systemImage: "checkmark.circle.fill")
            }
        }
        .displayName("I'm OK — Family Circle")
        .description("Queue an encrypted I'm OK. Requires Face ID/passcode so nobody can send a false all-clear from your locked phone. Not an emergency service.")
    }
}

struct NeedHelpControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "dev.koushiksaha.familycircle.control.needhelp") {
            ControlWidgetButton(action: SendNeedHelpIntent()) {
                Label("Need help", systemImage: "exclamationmark.triangle.fill")
            }
        }
        .displayName("Need help — Family Circle")
        .description("Queue an encrypted Need help for your family. Delivers over Bluetooth when a family phone is in range. Not an emergency service.")
    }
}

// MARK: - Home Screen widget (after unlock; big buttons for elderly users)

struct CheckInEntry: TimelineEntry {
    var date: Date
    var queuedCount: Int
    var circleCount: Int
}

struct CheckInProvider: TimelineProvider {
    func placeholder(in context: Context) -> CheckInEntry {
        CheckInEntry(date: Date(), queuedCount: 0, circleCount: 0)
    }

    func getSnapshot(in context: Context, completion: @escaping (CheckInEntry) -> Void) {
        completion(entry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CheckInEntry>) -> Void) {
        let next = Calendar.current.date(byAdding: .minute, value: 15, to: Date()) ?? Date()
        completion(Timeline(entries: [entry()], policy: .after(next)))
    }

    private func entry() -> CheckInEntry {
        CheckInEntry(date: Date(),
                     queuedCount: AppGroupStore.shared.outbox.count,
                     circleCount: AppGroupStore.shared.contacts.count)
    }
}

struct CheckInHomeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "dev.koushiksaha.familycircle.widget.checkin",
                            provider: CheckInProvider()) { entry in
            VStack(spacing: 10) {
                Text("Family Circle").font(.headline)
                if entry.circleCount == 0 {
                    Text("Pair family by QR in the app first.")
                        .font(.caption).multilineTextAlignment(.center)
                } else {
                    Button(intent: SendImOKIntent()) {
                        Label("I'm OK", systemImage: "checkmark.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    Button(intent: SendNeedHelpIntent()) {
                        Label("Need help", systemImage: "exclamationmark.triangle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    Text(entry.queuedCount == 0
                         ? "Nothing queued"
                         : "\(entry.queuedCount) queued — delivers when family is in Bluetooth range")
                        .font(.caption2).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding()
            .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Family check-in")
        .description("One-tap I'm OK / Need help. Queues encrypted, delivers over Bluetooth nearby. Not an emergency service.")
        .supportedFamilies([.systemMedium])
    }
}
