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
        store.register(type, module: module)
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

    package var isRunning: Bool { store.phase == .running }

    public func bootstrap() {
        guard store.phase == .registering else {
            preconditionFailure("ModuleBridge: bootstrap called twice: \(String(describing: ModuleBridge.self))")
        }
        // The whole tree finishes phase 1 before any module connects.
        TreeWalk.loadAll(store)
        TreeWalk.connectAll(store)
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

    /// Nil during "did end" events: the session has already ended by then.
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
