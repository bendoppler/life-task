import FeatureModuleKit

/// One module stream: the connection opened once, with sessions running on it.
@MainActor
public final class ModuleStreamEngine<Modules, Session: SessionName> {
    private let bootstrap: @MainActor (ModuleBridge) -> Modules
    private let bridge = ModuleBridge()
    private var built: Modules?
    private var isOpen = false

    public init(bootstrap: @escaping @MainActor (ModuleBridge) -> Modules) {
        self.bootstrap = bootstrap
    }

    /// Provides the App's dependencies, then runs the bootstrap closure, which must call `bridge.bootstrap()`.
    public func open(_ setUp: (DependencyProvider) -> Void = { _ in }) {
        guard !isOpen else {
            preconditionFailure("ModuleBridge: open called twice: \(String(describing: Self.self))")
        }
        isOpen = true
        setUp(DependencyProvider(bridge: bridge))
        built = bootstrap(bridge)
        guard bridge.isRunning else {
            preconditionFailure("ModuleBridge: bootstrap closure did not call bridge.bootstrap(): \(String(describing: Modules.self))")
        }
    }

    public var modules: Modules {
        requireOpen("modules")
        guard let built else {
            preconditionFailure("ModuleBridge: modules read before bootstrap finished: \(String(describing: Modules.self))")
        }
        return built
    }

    /// Nil during "did end" events: the session has already ended by then.
    public var currentSession: SessionIdentifier? { bridge.currentSession }

    public func beginSession(_ session: Session) {
        requireOpen("beginSession")
        bridge.beginSession(session)
    }

    public func endSession() {
        requireOpen("endSession")
        bridge.endSession()
    }

    public func authenticateSession() {
        requireOpen("authenticateSession")
        bridge.authenticateSession()
    }

    public func deauthenticateSession() {
        requireOpen("deauthenticateSession")
        bridge.deauthenticateSession()
    }

    public func sceneDidBecomeActive() {
        requireOpen("sceneDidBecomeActive")
        bridge.sceneDidBecomeActive()
    }

    public func sceneDidBecomeInactive() {
        requireOpen("sceneDidBecomeInactive")
        bridge.sceneDidBecomeInactive()
    }

    public func sceneDidEnterBackground() {
        requireOpen("sceneDidEnterBackground")
        bridge.sceneDidEnterBackground()
    }

    private func requireOpen(_ what: String) {
        guard isOpen else {
            preconditionFailure("ModuleBridge: \(what) before open: \(String(describing: Self.self))")
        }
    }
}
