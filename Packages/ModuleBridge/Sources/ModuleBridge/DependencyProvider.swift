/// What the App hands a module stream before its modules bootstrap.
/// Only `ModuleStreamEngine.open` hands one out.
@MainActor
public struct DependencyProvider {
    private let bridge: ModuleBridge

    package init(bridge: ModuleBridge) {
        self.bridge = bridge
    }

    public func provide<T>(_ type: T.Type, instance: T) {
        bridge.provide(type, instance: instance)
    }
}
