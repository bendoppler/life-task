import SwiftData

/// What a `read` block can do. There is no save, insert or delete:
/// PDCoreData asserted `isSavingAllowed == false` at runtime; here it is not even callable.
///
/// Models fetched here are only valid inside the block. Map them to `Sendable` values
/// before returning; the compiler rejects returning a `@Model` object.
public protocol ReadContext {
    func fetch<Model: PersistentModel>(
        _ descriptor: FetchDescriptor<Model>
    ) throws(DatabaseError) -> [Model]

    func fetchCount<Model: PersistentModel>(
        _ descriptor: FetchDescriptor<Model>
    ) throws(DatabaseError) -> Int

    /// The model with `id`. Throws `.notFound` if it does not exist.
    func model<Model: PersistentModel>(
        _ type: Model.Type,
        id: PersistentIdentifier
    ) throws(DatabaseError) -> Model
}

/// What a `write` block can do: everything a read can, plus changes.
/// Saving happens automatically when the block returns; there is no `save()` to forget.
public protocol WriteContext: ReadContext {
    func insert<Model: PersistentModel>(_ model: Model)

    func delete<Model: PersistentModel>(_ model: Model)
}
