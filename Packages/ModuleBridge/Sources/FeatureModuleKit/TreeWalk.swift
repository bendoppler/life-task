/// Walks the module tree in registration order. Only the root store for now.
@MainActor
package enum TreeWalk {
    package static func loadAll(_ store: ModuleStore) {
        for entry in store.modules { entry.module.moduleDidLoad(context: entry.context) }
    }

    package static func connectAll(_ store: ModuleStore) {
        for entry in store.modules { entry.module.moduleDidConnect(context: entry.context) }
    }
}
