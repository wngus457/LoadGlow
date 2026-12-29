import Sparkle
import SwiftUI

/// Checks GitHub for a new version once a day. Where to look and the key updates are signed with are in Info.plist.
@MainActor
final class Updater: NSObject, ObservableObject, SPUStandardUserDriverDelegate {
    /// A new version found in the background, until the user has dealt with it.
    @Published private(set) var newVersion: String?
    @Published private(set) var canCheck = false
    private var controller: SPUStandardUpdaterController!

    override init() {
        super.init()
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
        controller.updater.publisher(for: \.canCheckForUpdates).assign(to: &$canCheck)
    }

    /// Also brings up the window of an update that was already found.
    func check() { controller.checkForUpdates(nil) }

    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }

    /// A window that opens by itself would end up behind the others, so the panel tells about the update instead.
    nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        immediateFocus
    }

    nonisolated func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        let version = update.displayVersionString
        MainActor.assumeIsolated { newVersion = handleShowingUpdate ? nil : version }
    }

    nonisolated func standardUserDriverWillFinishUpdateSession() {
        MainActor.assumeIsolated { newVersion = nil }
    }
}
