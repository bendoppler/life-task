import Foundation

/// Forwards iCloud imports to `changes()` while sync is on.
///
/// SwiftData's iCloud mirroring posts Core Data's remote-change notification after each
/// import. The name is spelled out so DatabaseKit does not need to import Core Data.
final class RemoteChangeObserver: @unchecked Sendable {
    // `NSObjectProtocol` tokens are not Sendable; this one is only touched in init and deinit.
    private let token: any NSObjectProtocol

    init(feed: ChangeFeed) {
        token = NotificationCenter.default.addObserver(
            forName: Notification.Name("NSPersistentStoreRemoteChangeNotification"),
            object: nil,
            queue: nil
        ) { _ in
            feed.notify()
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(token)
    }
}
