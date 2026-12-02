/// Walks the module tree in registration order. Only the root store for now.
@MainActor
package enum TreeWalk {
    package static func loadAll(_ store: ModuleStore) {
        for entry in store.modules { entry.module.moduleDidLoad(context: entry.context) }
    }

    /// Delivers an event to every module, in registration order.
    package static func deliver(_ store: ModuleStore, _ event: (any FeatureModule) -> Void) {
        for entry in store.modules { event(entry.module) }
    }

    package static func connectAll(_ store: ModuleStore) {
        for entry in store.modules { entry.module.moduleDidConnect(context: entry.context) }
    }
}
