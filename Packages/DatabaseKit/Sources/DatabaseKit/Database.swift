import Foundation
import SwiftData

/// SwiftData implementation of `DatabaseProviding` (PDCoreData's `CoreData`).
public final class Database: DatabaseProviding {
    private let reader: ContextQueue
    private let writer: ContextQueue
    private let modelTypes: ModelTypes
    private let feed = ChangeFeed()
    private let remoteChanges: RemoteChangeObserver?

    public init(config: DatabaseConfig, model: DatabaseModel) throws(DatabaseError) {
        let container = try ContainerFactory.makeContainer(config: config, model: model)
        modelTypes = ModelTypes(types: model.models)
        reader = ContextQueue(container: container)
        writer = ContextQueue(container: container)
        if case .persistent(_, .iCloud) = config {
            remoteChanges = RemoteChangeObserver(feed: feed)
        } else {
            remoteChanges = nil
        }
    }

    public func read<T: Sendable>(
        _ block: @escaping @Sendable (any ReadContext) throws -> T
    ) async throws(DatabaseError) -> T {
        try await reader.perform(saving: false) { context in try block(context) }.value
    }

    public func write<T: Sendable>(
        _ block: @escaping @Sendable (any WriteContext) throws -> T
    ) async throws(DatabaseError) -> T {
        let result = try await writer.perform(saving: true, block)
        if result.saved { feed.notify() }
        return result.value
    }

    public func writeReturningID<Model: PersistentModel>(
        _ block: @escaping @Sendable (any WriteContext) throws -> Model
    ) async throws(DatabaseError) -> PersistentIdentifier {
        let result = try await writer.perform(saving: true, block) { model in model.persistentModelID }
        if result.saved { feed.notify() }
        return result.value
    }

    public func changes() async -> AsyncStream<Void> {
        feed.stream()
    }

    public func resetAndDeleteStore() async throws(DatabaseError) {
        try await writer.deleteAll(modelTypes)
        feed.notify()
    }
}
