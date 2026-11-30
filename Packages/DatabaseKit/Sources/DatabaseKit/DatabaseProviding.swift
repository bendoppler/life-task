import SwiftData

/// The database facade (PDCoreData's `CoreData` class).
///
/// One shared `ModelContainer` backs two background contexts, each owned by its own
/// `ModelActor`: a read context and a write context. Blocks run serially on their
/// context's actor (PDCoreData's `perform(.read)` / `perform(.write)`).
///
/// `T: Sendable` replaces PDCoreData's runtime `invalidAccess` check: `@Model` objects
/// are not `Sendable`, so returning one out of a block is a compile error.
public protocol DatabaseProviding: Sendable {
    /// Runs `block` on the read context.
    /// An error thrown by `block` is reported as `.operationFailed`,
    /// unless it is already a `DatabaseError`.
    func read<T: Sendable>(
        _ block: @escaping @Sendable (any ReadContext) throws -> T
    ) async throws(DatabaseError) -> T

    /// Runs `block` on the write context, then saves if anything changed.
    /// If `block` throws or the save fails, every change made in the block is rolled back.
    ///
    /// Do not return the `persistentModelID` of a model inserted in `block`: the save has not
    /// happened yet, so that id is temporary and stops resolving afterwards. Use
    /// `writeReturningID` for that.
    func write<T: Sendable>(
        _ block: @escaping @Sendable (any WriteContext) throws -> T
    ) async throws(DatabaseError) -> T

    /// Like `write`, but `block` returns a model (typically one it inserted) and this returns
    /// that model's permanent `persistentModelID`, read after the save.
    func writeReturningID<Model: PersistentModel>(
        _ block: @escaping @Sendable (any WriteContext) throws -> Model
    ) async throws(DatabaseError) -> PersistentIdentifier

    /// A new, independent stream per caller that emits once after every `write` that
    /// committed changes, and after every iCloud import when sync is on.
    /// Repositories re-read on each value. Replaces PDCoreData's Rx wrappers.
    func changes() async -> AsyncStream<Void>

    /// Deletes every stored model (PDCoreData's `resetAndDeletePersitentStore()`).
    /// Unlike PDCoreData, the database stays usable afterwards, starting empty.
    func resetAndDeleteStore() async throws(DatabaseError)
}
