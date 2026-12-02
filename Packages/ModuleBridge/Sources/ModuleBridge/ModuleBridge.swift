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

    public var currentSession: SessionIdentifier? { store.session }

    public func beginSession(_ name: some SessionName) {
        requireRunning("beginSession")
        if let active = store.session {
            preconditionFailure("ModuleBridge: beginSession while a session is active: \(active.rawValue)")
        }
        let id = SessionIdentifier(rawValue: name.rawValue)
        store.session = id
        deliverSession { $0.sessionWillBegin(id) }
        deliverSession { $0.sessionDidBegin(id) }
    }

    public func endSession() {
        let id = requireActiveSession("endSession")
        deliverSession { $0.sessionWillEnd(id) }
        store.session = nil
        deliverSession { $0.sessionDidEnd(id) }
    }

    public func authenticateSession() {
        let id = requireActiveSession("authenticateSession")
        deliverSession { $0.sessionDidAuthenticate(id) }
    }

    public func deauthenticateSession() {
        let id = requireActiveSession("deauthenticateSession")
        deliverSession { $0.sessionDidDeauthenticate(id) }
    }

    private func deliverSession(_ event: (any SessionModule) -> Void) {
        TreeWalk.deliver(store) { module in
            if let module = module as? any SessionModule { event(module) }
        }
    }

    private func requireActiveSession(_ what: String) -> SessionIdentifier {
        requireRunning(what)
        guard let id = store.session else {
            preconditionFailure("ModuleBridge: \(what) with no active session: \(String(describing: ModuleBridge.self))")
        }
        return id
    }

    private func requireRunning(_ what: String) {
        guard store.phase == .running else {
            preconditionFailure("ModuleBridge: \(what) called before bootstrap completed: \(String(describing: ModuleBridge.self))")
        }
    }
}
