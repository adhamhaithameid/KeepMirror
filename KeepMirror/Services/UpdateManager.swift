import AppKit
import Sparkle

/// Thin wrapper over Sparkle. The feed URL and public key live in Info.plist.
@MainActor
final class UpdateManager {

    static let shared = UpdateManager()

    private let updaterController = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil
    )

    func start() {
        updaterController.startUpdater()
    }

    var automaticallyChecks: Bool {
        get { updaterController.updater.automaticallyChecksForUpdates }
        set { updaterController.updater.automaticallyChecksForUpdates = newValue }
    }

    func checkForUpdates() {
        NSApp.activate(ignoringOtherApps: true)
        updaterController.checkForUpdates(nil)
    }
}
