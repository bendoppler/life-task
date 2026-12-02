/// Registry of modules for one bridge. Registration order is preserved.
/// Stores form a tree: the App's bridge at the root, child bridges below.
@MainActor
package final class ModuleStore {
    /// `loaded`: this store's modules finished phase 1 while its child stores
    /// are still loading. Nothing may provide, look up or make children then.
    package enum Phase { case registering, loading, loaded, connecting, running }

    package var modules: [(key: ObjectIdentifier, module: any FeatureModule, context: ModuleContext)] = []
    // weak: a parent owns its children strongly, so the child's link back up
    // must not retain the parent (and a parent may be released first).
    package weak var parent: ModuleStore?
    private let isRoot: Bool
    package var children: [(owner: ObjectIdentifier, store: ModuleStore)] = []
    package var phase: Phase = .registering
    package var capabilities: [ObjectIdentifier: Any] = [:]
    /// The active session. Only the root store's value is used.
    package var session: SessionIdentifier?

    package init(parent: ModuleStore? = nil) {
        self.parent = parent
        self.isRoot = parent == nil
    }

    /// The parent store; stops if a child outlived it.
    private func requireParent(_ name: String) -> ModuleStore {
        guard let parent else {
            preconditionFailure("ModuleBridge: parent bridge released before a lookup through its child: \(name)")
        }
        return parent
    }

    private func root(_ name: String) -> ModuleStore {
        isRoot ? self : requireParent(name).root(name)
    }

    /// This store and every store below it, parents before children.
    private var subtree: [ModuleStore] {
        [self] + children.flatMap { $0.store.subtree }
    }

    /// Keys of every module registered anywhere in the tree.
    package var allModuleKeys: Set<ObjectIdentifier> {
        Set(root("module keys").subtree.flatMap { $0.modules.map(\.key) })
    }

    /// Every module registered anywhere in the tree.
    package var allModuleObjects: Set<ObjectIdentifier> {
        Set(root("modules").subtree.flatMap { $0.modules.map { ObjectIdentifier($0.module) } })
    }

    /// Adds a module, refusing duplicates, non-conformers and capabilities
    /// coming back as features. The caller checks the phase.
    package func register<P>(_ type: P.Type, module: some FeatureModule) {
        let name = String(describing: type)
        guard module as? P != nil else {
            preconditionFailure("ModuleBridge: module does not conform to registered type: \(name)")
        }
        let key = ObjectIdentifier(type)
        guard !modules.contains(where: { $0.key == key }) else {
            preconditionFailure("ModuleBridge: duplicate registration: \(name)")
        }
        let tree = root(name).subtree
        guard !tree.contains(where: { $0.capabilities[key] != nil }) else {
            preconditionFailure("ModuleBridge: registered type is already a capability key: \(name)")
        }
        guard !tree.contains(where: { $0.capabilities.values.contains { Self.isSameObject($0, module) } }) else {
            preconditionFailure("ModuleBridge: a module already provided as a capability cannot be registered: \(name)")
        }
        modules.append((key, module, ModuleContext(store: self, owner: key)))
    }

    /// Stores a capability, refusing duplicates and the module back door.
    package func addCapability<T>(_ type: T.Type, instance: T) {
        let key = ObjectIdentifier(type)
        let name = String(describing: type)
        guard capabilities[key] == nil else {
            preconditionFailure("ModuleBridge: capability provided twice: \(name)")
        }
        guard !allModuleKeys.contains(key) else {
            preconditionFailure("ModuleBridge: capability key is a registered feature type: \(name)")
        }
        guard !(instance is ChildModuleBridge) else {
            preconditionFailure("ModuleBridge: a child bridge cannot be provided as a capability: \(name)")
        }
        if Swift.type(of: instance as Any) is AnyClass {
            guard !allModuleObjects.contains(ObjectIdentifier(instance as AnyObject)) else {
                preconditionFailure("ModuleBridge: a registered module cannot be provided as a capability: \(name)")
            }
        }
        capabilities[key] = instance
    }

    /// Looks in this store, then each parent up to the root. Never down.
    package func lookupCapability<T>(_ type: T.Type) -> T {
        let name = String(describing: type)
        if let value = capabilities[ObjectIdentifier(type)] as? T { return value }
        guard !isRoot else {
            preconditionFailure("ModuleBridge: capability not provided: \(name)")
        }
        return requireParent(name).lookupCapability(type)
    }

    private static func isSameObject(_ value: Any, _ object: AnyObject) -> Bool {
        Swift.type(of: value) is AnyClass && (value as AnyObject) === object
    }
}
