/// A small tree of sub-modules that only its owning module knows about.
/// Sub-modules inherit capabilities from above; nothing here reaches the
/// parent's features, and the parent never sees what the child provides.
@MainActor
public final class ChildModuleBridge {
    // strong: the owner keeps the bridge to resolve its sub-modules later.
    let store: ModuleStore

    init(store: ModuleStore) {
        self.store = store
    }

    /// Register one of the owner's sub-modules. Only in the owner's `moduleDidLoad`.
    public func register<P>(_ type: P.Type, module: some FeatureModule) {
        guard store.phase == .registering else {
            preconditionFailure("ModuleBridge: register on a child bridge after its phase 1: \(String(describing: type))")
        }
        store.register(type, module: module)
    }

    /// One of this child's sub-modules. Only once the child's phase 2 is done.
    public func resolve<P>(_ type: P.Type) -> P {
        let name = String(describing: type)
        guard store.phase == .running else {
            preconditionFailure("ModuleBridge: resolve on a child bridge before its phase 2 is done: \(name)")
        }
        guard let module = store.modules.first(where: { $0.key == ObjectIdentifier(type) })?.module as? P else {
            preconditionFailure("ModuleBridge: resolve of an unregistered sub-module: \(name)")
        }
        return module
    }
}
