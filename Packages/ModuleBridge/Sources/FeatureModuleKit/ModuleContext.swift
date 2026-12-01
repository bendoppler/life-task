/// What a module sees of the bridge. Capabilities are added in later tasks.
@MainActor
public final class ModuleContext {
    let store: ModuleStore
    let owner: ObjectIdentifier

    package init(store: ModuleStore, owner: ObjectIdentifier) {
        self.store = store
        self.owner = owner
    }
}
