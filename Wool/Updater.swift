import Observation
import Sparkle

/// Sparkle's updater: it checks for updates on its own schedule, and when
/// asked from the menu's Check for Updates…. The feed and the key that
/// updates are signed with are Info.plist's SUFeedURL and SUPublicEDKey.
@MainActor
@Observable
final class Updater {
    private(set) var canCheckForUpdates = false

    private let controller = SPUStandardUpdaterController(
        startingUpdater: true,
        updaterDelegate: nil,
        userDriverDelegate: nil
    )
    @ObservationIgnored private var observation: NSKeyValueObservation?

    init() {
        observation = controller.updater.observe(
            \.canCheckForUpdates,
            options: [.initial, .new]
        ) { [weak self] _, change in
            let canCheck = change.newValue ?? false
            Task { @MainActor in
                self?.canCheckForUpdates = canCheck
            }
        }
    }

    func checkForUpdates() {
        controller.updater.checkForUpdates()
    }
}
