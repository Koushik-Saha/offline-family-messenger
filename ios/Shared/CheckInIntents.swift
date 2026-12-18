import Foundation
import AppIntents
import LocalAuthentication

/// Emergency check-in intents: iOS 18 Control (Lock Screen / Control
/// Center / Action button), Siri, Home Screen widget.
///
/// Asymmetric protection (FC-05): a false "Need help" is cheap, a false
/// "I'm OK" can stop a search. So Need help = one tap, no auth, ever.
/// I'm OK via intent = device authentication (Face ID / passcode) +
/// 5-minute rate limit + origin tag shown to family. In-app I'm OK uses
/// a confirmation dialog + undo window instead (ContentView).
/// Lock Screen *widget* buttons are inactive while locked — Controls
/// are the emergency path, widgets are after-unlock convenience.
public enum CheckInChoice: String, AppEnum {
    case imOK = "I'm OK"
    case needHelp = "Need help"
    case needMedicine = "Need medicine"
    case meetAtPlanPoint = "Meet at plan point"

    public static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "Check-in")
    }
    public static var caseDisplayRepresentations: [CheckInChoice: DisplayRepresentation] {
        [.imOK: "I'm OK", .needHelp: "Need help",
         .needMedicine: "Need medicine", .meetAtPlanPoint: "Meet at plan point"]
    }
    public var messageKind: MessageKind {
        switch self {
        case .imOK: return .imOK
        case .needHelp: return .needHelp
        case .needMedicine: return .needMedicine
        case .meetAtPlanPoint: return .meetAtPlanPoint
        }
    }
}

private func performCheckIn(_ choice: CheckInChoice,
                            origin: SendOrigin) async -> String {
    if choice == .imOK {
        let context = LAContext()
        var error: NSError?
        let canAuth = context.canEvaluatePolicy(
            .deviceOwnerAuthentication, error: &error)
        if canAuth {
            let ok = await withCheckedContinuation { continuation in
                context.evaluatePolicy(
                    .deviceOwnerAuthentication,
                    localizedReason: "Confirm it's really you sending I'm OK") { success, _ in
                    continuation.resume(returning: success)
                }
            }
            if !ok {
                return "I'm OK not sent — authentication failed. Need help still works without authentication."
            }
        }
        // No passcode set on device: rate limit + origin tag still apply;
        // documented residual risk, family drill should set a passcode.
    }
    let result = (try? OutboxService.sendToCircle(
        kind: choice.messageKind, origin: origin))
    guard let result else { return "Could not queue check-in. Open the app and try again." }
    if result.cooldownSeconds > 0 {
        let mins = max(1, Int((result.cooldownSeconds / 60).rounded(.up)))
        return "\(choice.rawValue) was already sent recently. Wait about \(mins) minute(s) to send again."
    }
    if result.queued == 0 {
        return "No family circle yet. Open the app and pair by QR code first."
    }
    return "\(choice.rawValue) queued for \(result.queued) family member(s). It will deliver when a family phone is in Bluetooth range. Not delivered yet."
}

/// Generic intent (medicine / meet / widget). I'm OK routed through the
/// same authenticated path if chosen here.
public struct SendCheckInIntent: AppIntent {
    public static var title: LocalizedStringResource = "Send family check-in"
    public static var description = IntentDescription(
        "Encrypts and queues a check-in for your family circle. Delivers over Bluetooth when a family phone is in range — no internet needed. Not an emergency service.")
    public static var openAppWhenRun: Bool = false
    @Parameter(title: "Check-in") public var choice: CheckInChoice
    public init() { self.choice = .needHelp }
    public init(choice: CheckInChoice) { self.choice = choice }
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: await performCheckIn(choice, origin: .lockScreenControl))
    }
}

/// Dedicated Need help intent: one tap, no authentication, Action button.
public struct SendNeedHelpIntent: AppIntent {
    public static var title: LocalizedStringResource = "Need help — family"
    public static var description = IntentDescription(
        "Queue an encrypted Need help for your family circle. No unlock needed. Not an emergency service — call emergency services if you can.")
    public static var openAppWhenRun: Bool = false
    public init() {}
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: await performCheckIn(.needHelp, origin: .lockScreenControl))
    }
}

/// Dedicated I'm OK intent: authenticated + rate-limited (FC-05).
public struct SendImOKIntent: AppIntent {
    public static var title: LocalizedStringResource = "I'm OK — family"
    public static var description = IntentDescription(
        "Queue an encrypted I'm OK for your family circle. Requires Face ID or passcode so nobody else can send a false all-clear from your locked phone.")
    public static var openAppWhenRun: Bool = false
    public init() {}
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: await performCheckIn(.imOK, origin: .lockScreenControl))
    }
}

public struct FamilyCircleShortcuts: AppShortcutsProvider {
    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SendNeedHelpIntent(),
            phrases: ["Need help in \(.applicationName)",
                      "Send need help with \(.applicationName)"],
            shortTitle: "Need help",
            systemImageName: "exclamationmark.triangle")
        AppShortcut(
            intent: SendImOKIntent(),
            phrases: ["I'm OK in \(.applicationName)",
                      "Send I'm OK with \(.applicationName)"],
            shortTitle: "I'm OK",
            systemImageName: "checkmark.circle")
    }
}
