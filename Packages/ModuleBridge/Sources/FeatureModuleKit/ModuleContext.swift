/// What a module sees of the bridge.
@MainActor
public final class ModuleContext {
    // unowned: the store owns its contexts, so it always outlives them;
    // a strong reference here would be a retain cycle.
    // A context must not outlive its bridge (using it afterwards traps).
    unowned let store: ModuleStore
    let owner: ObjectIdentifier

    package init(store: ModuleStore, owner: ObjectIdentifier) {
        self.store = store
        self.owner = owner
    }

    /// Offer a capability to the App and to modules that look it up. Allowed only in `moduleDidLoad`.
    public func provide<T>(_ type: T.Type, instance: T) {
        guard store.phase == .loading else {
            preconditionFailure("ModuleBridge: provide outside moduleDidLoad: \(String(describing: type))")
        }
        store.addCapability(type, instance: instance)
    }

    /// Look up a capability. Allowed from `moduleDidConnect` on.
    public func capability<T>(_ type: T.Type) -> T {
        guard store.phase == .connecting || store.phase == .running else {
            preconditionFailure("ModuleBridge: capability before moduleDidConnect: \(String(describing: type))")
        }
        return store.lookupCapability(type)
    }

    /// Only in `moduleDidLoad`, at most once per module. The calling module owns the child.
    public func makeChildBridge() -> ChildModuleBridge {
        let name = String(describing: ChildModuleBridge.self)
        guard store.phase == .loading else {
            preconditionFailure("ModuleBridge: makeChildBridge outside moduleDidLoad: \(name)")
        }
        guard !store.children.contains(where: { $0.owner == owner }) else {
            preconditionFailure("ModuleBridge: makeChildBridge called twice by one module: \(name)")
        }
        let child = ModuleStore(parent: store)
        store.children.append((owner, child))
        return ChildModuleBridge(store: child)
    }
}
