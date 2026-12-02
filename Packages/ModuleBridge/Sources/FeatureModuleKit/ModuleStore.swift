/// Registry of modules for one bridge. Registration order is preserved.
@MainActor
package final class ModuleStore {
    package enum Phase { case registering, loading, connecting, running }

    package var modules: [(key: ObjectIdentifier, module: any FeatureModule, context: ModuleContext)] = []
    // weak: a parent owns its children strongly, so the child's link back up
    // must not retain the parent (and a parent may be released first).
    package weak var parent: ModuleStore?
    package var children: [(owner: ObjectIdentifier, store: ModuleStore)] = []
    package var phase: Phase = .registering
    package var capabilities: [ObjectIdentifier: Any] = [:]
    /// The active session. Only the root store's value is used.
    package var session: SessionIdentifier?

    package init(parent: ModuleStore? = nil) {
        self.parent = parent
    }

    /// Stores a capability, refusing duplicates and the module back door.
    package func addCapability<T>(_ type: T.Type, instance: T) {
        let key = ObjectIdentifier(type)
        let name = String(describing: type)
        guard capabilities[key] == nil else {
            preconditionFailure("ModuleBridge: capability provided twice: \(name)")
        }
        guard !modules.contains(where: { $0.key == key }) else {
            preconditionFailure("ModuleBridge: capability key is a registered feature type: \(name)")
        }
        if Swift.type(of: instance as Any) is AnyClass {
            let object = instance as AnyObject
            guard !modules.contains(where: { $0.module === object }) else {
                preconditionFailure("ModuleBridge: a registered module cannot be provided as a capability: \(name)")
            }
        }
        capabilities[key] = instance
    }

    package func lookupCapability<T>(_ type: T.Type) -> T {
        guard let value = capabilities[ObjectIdentifier(type)] as? T else {
            preconditionFailure("ModuleBridge: capability not provided: \(String(describing: type))")
        }
        return value
    }
}
