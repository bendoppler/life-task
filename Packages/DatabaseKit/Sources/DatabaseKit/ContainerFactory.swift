import Foundation
import SwiftData
import Synchronization

/// Builds the `ModelContainer` for a config (PDCoreData's `CoreDataStack` + `CoreDataUtil`).
enum ContainerFactory {
    /// Core Data is not safe against two containers for the same `@Model` types loading at
    /// the same moment: both write shared per-entity state while creating SQLite triggers,
    /// which crashed with EXC_BAD_ACCESS in parallel tests. Building one container at a time
    /// costs nothing in the app, which builds one at launch.
    private static let creationLock = Mutex(())

    static func makeContainer(
        config: DatabaseConfig,
        model: DatabaseModel
    ) throws(DatabaseError) -> ModelContainer {
        try creationLock.withLock { _ throws(DatabaseError) -> ModelContainer in
            try makeContainerUnlocked(config: config, model: model)
        }
    }

    private static func makeContainerUnlocked(
        config: DatabaseConfig,
        model: DatabaseModel
    ) throws(DatabaseError) -> ModelContainer {
        let schema = Schema(model.models)
        let configuration: ModelConfiguration

        switch config {
        case .inMemory:
            // A unique name keeps separate in-memory databases from sharing one store.
            configuration = ModelConfiguration(
                UUID().uuidString,
                schema: schema,
                isStoredInMemoryOnly: true,
                groupContainer: .none,
                cloudKitDatabase: .none
            )
        case let .persistent(url, sync):
            try createParentDirectory(of: url)
            configuration = ModelConfiguration(
                schema: schema,
                url: url,
                // Must be explicit: SwiftData's default `.automatic` turns on iCloud
                // whenever the app has the entitlement.
                cloudKitDatabase: sync.cloudKitDatabase
            )
        }

        do {
            return try ModelContainer(
                for: schema,
                migrationPlan: model.migrationPlan,
                configurations: [configuration]
            )
        } catch {
            throw DatabaseError.storeLoadFailed(reason: String(describing: error))
        }
    }

    private static func createParentDirectory(of url: URL) throws(DatabaseError) {
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
        } catch {
            throw DatabaseError.storeLoadFailed(reason: String(describing: error))
        }
    }
}

extension DatabaseSync {
    var cloudKitDatabase: ModelConfiguration.CloudKitDatabase {
        switch self {
        case .none: .none
        case let .iCloud(containerIdentifier): .private(containerIdentifier)
        }
    }
}
