/// Registry of modules for one bridge. Registration order is preserved.
package final class ModuleStore {
    package enum Phase { case registering, loading, connecting, running }

    package var modules: [(key: ObjectIdentifier, module: any FeatureModule, context: ModuleContext)] = []
    package var parent: ModuleStore?
    package var children: [(owner: ObjectIdentifier, store: ModuleStore)] = []
    package var phase: Phase = .registering

    package init(parent: ModuleStore? = nil) {
        self.parent = parent
    }
}
