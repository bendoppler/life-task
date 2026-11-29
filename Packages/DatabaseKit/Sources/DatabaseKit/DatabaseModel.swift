import SwiftData

/// What the database stores (PDCoreData's `CoreDataModel`).
///
/// SwiftData has no `.momd` file, so instead of a model name and bundle this carries
/// the `@Model` types of every feature, plus the migration plan between schema versions.
public struct DatabaseModel {
    /// Every `@Model` type in the app's current schema version.
    public let models: [any PersistentModel.Type]

    /// Staged migrations between `VersionedSchema`s. `nil` means lightweight migration only,
    /// which PDCoreData also enabled automatically.
    public let migrationPlan: (any SchemaMigrationPlan.Type)?

    public init(
        models: [any PersistentModel.Type],
        migrationPlan: (any SchemaMigrationPlan.Type)? = nil
    ) {
        self.models = models
        self.migrationPlan = migrationPlan
    }
}
