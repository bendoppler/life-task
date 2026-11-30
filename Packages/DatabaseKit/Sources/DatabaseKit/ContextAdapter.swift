import Foundation
import SwiftData

/// Exposes a `ModelContext` through `ReadContext` / `WriteContext`.
/// `read` blocks only ever see it as `any ReadContext`.
struct ContextAdapter: WriteContext {
    let context: ModelContext

    func fetch<Model: PersistentModel>(
        _ descriptor: FetchDescriptor<Model>
    ) throws(DatabaseError) -> [Model] {
        do {
            return try context.fetch(descriptor)
        } catch {
            throw DatabaseError.fetchFailed(reason: String(describing: error))
        }
    }

    func fetchCount<Model: PersistentModel>(
        _ descriptor: FetchDescriptor<Model>
    ) throws(DatabaseError) -> Int {
        do {
            return try context.fetchCount(descriptor)
        } catch {
            throw DatabaseError.fetchFailed(reason: String(describing: error))
        }
    }

    func model<Model: PersistentModel>(
        _ type: Model.Type,
        id: PersistentIdentifier
    ) throws(DatabaseError) -> Model {
        // `ModelContext.model(for:)` returns a placeholder even for deleted ids,
        // so fetch to know whether the model really exists.
        var descriptor = FetchDescriptor<Model>(predicate: #Predicate { $0.persistentModelID == id })
        descriptor.fetchLimit = 1
        guard let model = try fetch(descriptor).first else {
            throw DatabaseError.notFound
        }
        return model
    }

    func insert<Model: PersistentModel>(_ model: Model) {
        context.insert(model)
    }

    func delete<Model: PersistentModel>(_ model: Model) {
        context.delete(model)
    }
}
