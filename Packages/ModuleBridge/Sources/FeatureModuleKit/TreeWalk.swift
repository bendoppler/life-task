/// Walks the store tree in registration order and sets each store's phase.
@MainActor
package enum TreeWalk {
    /// Phase 1: a store's modules in order, then each child store in creation order.
    package static func loadAll(_ store: ModuleStore) {
        store.phase = .loading
        for entry in store.modules { entry.module.moduleDidLoad(context: entry.context) }
        store.phase = .loaded
        for child in store.children { loadAll(child.store) }
    }

    /// Phase 2, in the same order as phase 1. A store runs once its subtree has connected.
    package static func connectAll(_ store: ModuleStore) {
        store.phase = .connecting
        for entry in store.modules { entry.module.moduleDidConnect(context: entry.context) }
        for child in store.children { connectAll(child.store) }
        store.phase = .running
    }

    /// Each module in order, then that module's own child subtree.
    package static func deliver(_ store: ModuleStore, _ event: (any FeatureModule) -> Void) {
        for entry in store.modules {
            event(entry.module)
            for child in store.children where child.owner == entry.key { deliver(child.store, event) }
        }
    }
}
