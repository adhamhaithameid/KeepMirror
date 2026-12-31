import AppIntents
import Foundation

// Siri, Shortcuts and Spotlight actions.

struct OpenMirrorIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Mirror"
    static let description = IntentDescription("Opens the KeepMirror camera preview.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        try await AppEnvironment.current().statusItemController.openPopover()
        return .result()
    }
}

struct CloseMirrorIntent: AppIntent {
    static let title: LocalizedStringResource = "Close Mirror"
    static let description = IntentDescription("Closes the mirror and turns the camera off.")

    @MainActor
    func perform() async throws -> some IntentResult {
        AppEnvironment.live?.statusItemController.closePopover()
        return .result()
    }
}

struct CapturePhotoIntent: AppIntent {
    static let title: LocalizedStringResource = "Take Mirror Photo"
    static let description = IntentDescription("Opens the mirror, takes a photo and returns the saved file.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> {
        let environment = try await AppEnvironment.current()
        environment.statusItemController.openPopover()
        guard let url = await environment.controller.captureWhenReady() else {
            throw KeepMirrorIntentError.captureFailed
        }
        return .result(value: IntentFile(fileURL: url))
    }
}

struct MirrorStreakIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Mirror Streak"
    static let description = IntentDescription("Returns your current daily streak.")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        let streak = UsageStats.load(from: .standard).currentStreak()
        return .result(value: streak, dialog: "Your KeepMirror streak is \(streak) days.")
    }
}

enum KeepMirrorIntentError: Error, CustomLocalizedStringResourceConvertible {
    case notReady, captureFailed

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .notReady:      "KeepMirror is still starting. Try again."
        case .captureFailed: "KeepMirror could not take a photo. Check camera access."
        }
    }
}

struct KeepMirrorShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenMirrorIntent(),
            phrases: ["Open \(.applicationName)", "Show my \(.applicationName)"],
            shortTitle: "Open Mirror",
            systemImageName: "camera.viewfinder"
        )
        AppShortcut(
            intent: CapturePhotoIntent(),
            phrases: ["Take a photo with \(.applicationName)", "\(.applicationName) photo"],
            shortTitle: "Take Photo",
            systemImageName: "camera.fill"
        )
        AppShortcut(
            intent: CloseMirrorIntent(),
            phrases: ["Close \(.applicationName)"],
            shortTitle: "Close Mirror",
            systemImageName: "xmark.circle"
        )
        AppShortcut(
            intent: MirrorStreakIntent(),
            phrases: ["\(.applicationName) streak"],
            shortTitle: "My Streak",
            systemImageName: "flame.fill"
        )
    }
}
