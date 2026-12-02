import FeatureModuleKit

/// Host-side registry. Register modules, then bootstrap once.
@MainActor
public final class ModuleBridge {
    private let store = ModuleStore()

    public init() {}

    public func register<P>(_ type: P.Type, module: some FeatureModule) {
        guard store.phase == .registering else {
            preconditionFailure("ModuleBridge: register after bootstrap: \(String(describing: type))")
        }
        guard module as? P != nil else {
            preconditionFailure("ModuleBridge: module does not conform to registered type: \(String(describing: type))")
        }
        let key = ObjectIdentifier(type)
        guard !store.modules.contains(where: { $0.key == key }) else {
            preconditionFailure("ModuleBridge: duplicate registration: \(String(describing: type))")
        }
        store.modules.append((key, module, ModuleContext(store: store, owner: key)))
    }

    /// Offer an App-level capability. Allowed only before `bootstrap()`.
    public func provide<T>(_ type: T.Type, instance: T) {
        guard store.phase == .registering else {
            preconditionFailure("ModuleBridge: provide after bootstrap: \(String(describing: type))")
        }
        store.addCapability(type, instance: instance)
    }

    public func capability<T>(_ type: T.Type) -> T {
        store.lookupCapability(type)
    }

    public func bootstrap() {
        guard store.phase == .registering else {
            preconditionFailure("ModuleBridge: bootstrap called twice: \(String(describing: ModuleBridge.self))")
        }
        store.phase = .loading
        TreeWalk.loadAll(store)
        store.phase = .connecting
        TreeWalk.connectAll(store)
        store.phase = .running
    }

    public func sceneDidBecomeActive() {
        requireRunning("sceneDidBecomeActive")
        TreeWalk.deliver(store) { $0.sceneDidBecomeActive() }
    }

    public func sceneDidBecomeInactive() {
        requireRunning("sceneDidBecomeInactive")
        TreeWalk.deliver(store) { $0.sceneDidBecomeInactive() }
    }

    public func sceneDidEnterBackground() {
        requireRunning("sceneDidEnterBackground")
        TreeWalk.deliver(store) { $0.sceneDidEnterBackground() }
    }

    private func requireRunning(_ what: String) {
        guard store.phase == .running else {
            preconditionFailure("ModuleBridge: \(what) before bootstrap: \(String(describing: ModuleBridge.self))")
        }
    }
}
