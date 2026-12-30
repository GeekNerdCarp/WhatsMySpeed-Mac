import Sparkle

/// Updates come from Sparkle, which reads the appcast on this project's GitHub releases and
/// checks each download's signature before installing it.
@MainActor
final class UpdateService {
    static let shared = UpdateService()

    private let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil,
                                                          userDriverDelegate: nil)

    /// Sparkle stores this in the app's preferences.
    var automaticallyChecks: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set { controller.updater.automaticallyChecksForUpdates = newValue }
    }

    func checkForUpdates() { controller.checkForUpdates(nil) }
}
