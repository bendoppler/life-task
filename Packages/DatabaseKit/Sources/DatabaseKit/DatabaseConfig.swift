import Foundation

/// Where the database keeps its data (PDCoreData's `CoreDataConfig`).
public enum DatabaseConfig: Sendable, Equatable {
    /// Nothing touches disk. Use for unit tests and previews. Never synced.
    case inMemory

    /// SQLite store at this absolute file URL. Missing parent directories are created.
    /// Local only unless `sync` turns on iCloud.
    case persistent(url: URL, sync: DatabaseSync = .none)
}

/// Optional iCloud sync for a persistent store. Off by default.
///
/// This only switches on SwiftData's built-in mirroring; DatabaseKit never imports CloudKit.
/// Direct CloudKit work (sharing, public database, custom records) belongs in a separate package.
public enum DatabaseSync: Sendable, Equatable {
    /// Local store only.
    case none

    /// Mirror the store into the user's private iCloud database of this container
    /// (e.g. `"iCloud.com.example.LifeTask"`). Every `@Model` must then be CloudKit-compatible:
    /// all properties optional or defaulted, no `@Attribute(.unique)`, optional relationships.
    case iCloud(containerIdentifier: String)
}
