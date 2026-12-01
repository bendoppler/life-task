import Testing
import FeatureModuleKit
import ModuleBridge

@MainActor protocol Clock { var now: Int { get } }
@MainActor final class FixedClock: Clock { let now = 42 }
struct Settings: Sendable, Equatable { var theme: String }

@MainActor
final class CapabilityProbe: FeatureModule {
    nonisolated(unsafe) static var seen: [String: Int] = [:]
    func moduleDidLoad(context: ModuleContext) {
        context.provide(Settings.self, instance: Settings(theme: "dark"))
    }
    func moduleDidConnect(context: ModuleContext) {
        CapabilityProbe.seen["theme"] = context.capability(Settings.self).theme.count
        CapabilityProbe.seen["clock"] = context.capability(Clock.self).now
    }
}

@MainActor
struct CapabilityTests {
    @Test("a capability provided by the App is visible to modules in phase 2")
    func appCapabilityVisible() {
        CapabilityProbe.seen = [:]
        let bridge = ModuleBridge()
        bridge.provide(Clock.self, instance: FixedClock())
        bridge.register(CapabilityProbe.self, module: CapabilityProbe())
        bridge.bootstrap()
        #expect(CapabilityProbe.seen["clock"] == 42)
    }

    @Test("a capability provided by a module in phase 1 is visible to other modules in phase 2 and to the App after bootstrap")
    func moduleCapabilityVisible() {
        CapabilityProbe.seen = [:]
        let bridge = ModuleBridge()
        bridge.provide(Clock.self, instance: FixedClock())
        bridge.register(CapabilityProbe.self, module: CapabilityProbe())
        bridge.bootstrap()
        #expect(CapabilityProbe.seen["theme"] == 4)
        #expect(bridge.capability(Settings.self) == Settings(theme: "dark"))
    }

    @Test("a struct capability can be provided and looked up")
    func structCapability() {
        let bridge = ModuleBridge()
        bridge.provide(Settings.self, instance: Settings(theme: "light"))
        #expect(bridge.capability(Settings.self).theme == "light")
    }
}
