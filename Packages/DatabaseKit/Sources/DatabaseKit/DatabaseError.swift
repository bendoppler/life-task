/// Every failure DatabaseKit reports (PDCoreData's `CoreDataError`).
/// Feature Data layers map it into their own `RepositoryError`.
public enum DatabaseError: Error, Sendable, Equatable {
    /// The store could not be opened or created (bad schema, failed migration, unreadable file).
    case storeLoadFailed(reason: String)
    /// No model exists for the given identifier (never inserted, or already deleted).
    case notFound
    /// A fetch or count was rejected by SwiftData.
    case fetchFailed(reason: String)
    /// Saving after a `write` block failed. The write was rolled back.
    case saveFailed(reason: String)
    /// A `read` or `write` block threw an error of its own. Any write was rolled back.
    case operationFailed(reason: String)
    /// The store file could not be removed by `resetAndDeleteStore()`.
    case deleteFailed(reason: String)
}
