/// A feature's entry point into the app. Hooks run on the main actor.
@MainActor
public protocol FeatureModule: AnyObject {
    init()
    /// Phase 1: every module is loaded before any is connected.
    func moduleDidLoad(context: ModuleContext)
    /// Phase 2: all modules are loaded; safe to reach other modules.
    func moduleDidConnect(context: ModuleContext)
    func sceneDidBecomeActive()
    func sceneDidBecomeInactive()
    func sceneDidEnterBackground()
}

public extension FeatureModule {
    func moduleDidLoad(context: ModuleContext) {}
    func moduleDidConnect(context: ModuleContext) {}
    func sceneDidBecomeActive() {}
    func sceneDidBecomeInactive() {}
    func sceneDidEnterBackground() {}
}
