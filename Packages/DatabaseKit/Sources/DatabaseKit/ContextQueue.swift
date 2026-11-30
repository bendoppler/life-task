import SwiftData

/// Serial queue for one side of the database (PDCoreData's read or write context).
///
/// Each operation gets a fresh `ModelContext` on the shared container, so reads never see
/// stale cached objects and a failed operation is rolled back simply by discarding it.
actor ContextQueue {
    private let container: ModelContainer

    init(container: ModelContainer) {
        self.container = container
    }

    func perform<T: Sendable>(
        saving: Bool,
        _ block: @Sendable (any WriteContext) throws -> T
    ) throws(DatabaseError) -> (value: T, saved: Bool) {
        let context = ModelContext(container)
        context.autosaveEnabled = false

        let value: T
        do {
            value = try block(ContextAdapter(context: context))
        } catch let error as DatabaseError {
            throw error
        } catch {
            throw DatabaseError.operationFailed(reason: String(describing: error))
        }

        guard saving, context.hasChanges else {
            return (value, false)
        }
        do {
            try context.save()
        } catch {
            throw DatabaseError.saveFailed(reason: String(describing: error))
        }
        return (value, true)
    }

    /// Deletes every model of every registered type in one save.
    /// (`ModelContainer.deleteAllData()` would detach the store and leave the container unusable.)
    func deleteAll(_ modelTypes: ModelTypes) throws(DatabaseError) {
        let context = ModelContext(container)
        context.autosaveEnabled = false
        do {
            for type in modelTypes.types {
                try Self.deleteAll(type, in: context)
            }
            try context.save()
        } catch {
            throw DatabaseError.deleteFailed(reason: String(describing: error))
        }
    }

    private static func deleteAll<Model: PersistentModel>(
        _ type: Model.Type,
        in context: ModelContext
    ) throws {
        try context.delete(model: type)
    }
}

/// The schema's `@Model` types, kept so `resetAndDeleteStore()` knows what to delete.
/// Metatypes are immutable, so sharing them across actors is safe.
struct ModelTypes: @unchecked Sendable {
    let types: [any PersistentModel.Type]
}
