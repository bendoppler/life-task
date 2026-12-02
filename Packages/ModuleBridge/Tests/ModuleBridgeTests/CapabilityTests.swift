import Testing
import FeatureModuleKit
import ModuleBridge

@MainActor protocol TestClock { var now: Int { get } }
@MainActor final class FixedClock: TestClock { let now = 42 }
struct Settings: Sendable, Equatable { var theme: String }

@MainActor
final class CapabilityProbe: FeatureModule {
    static var seen: [String: Int] = [:]
    func moduleDidLoad(context: ModuleContext) {
        context.provide(Settings.self, instance: Settings(theme: "dark"))
    }
    func moduleDidConnect(context: ModuleContext) {
        CapabilityProbe.seen["clock"] = context.capability(TestClock.self).now
    }
}

@MainActor protocol ThemeReading {}

@MainActor
final class ThemeReader: FeatureModule, ThemeReading {
    static var theme: Settings?
    func moduleDidConnect(context: ModuleContext) {
        ThemeReader.theme = context.capability(Settings.self)
    }
}

@MainActor
struct CapabilityTests {
    @Test("a capability provided by the App is visible to modules in phase 2")
    func appCapabilityVisible() {
        CapabilityProbe.seen = [:]
        let bridge = ModuleBridge()
        bridge.provide(TestClock.self, instance: FixedClock())
        bridge.register(CapabilityProbe.self, module: CapabilityProbe())
        bridge.bootstrap()
        #expect(CapabilityProbe.seen["clock"] == 42)
    }

    @Test("a capability provided by a module in phase 1 is visible to other modules in phase 2 and to the App after bootstrap")
    func moduleCapabilityVisible() {
        ThemeReader.theme = nil
        let bridge = ModuleBridge()
        bridge.provide(TestClock.self, instance: FixedClock())
        bridge.register(CapabilityProbe.self, module: CapabilityProbe())
        bridge.register(ThemeReading.self, module: ThemeReader())
        bridge.bootstrap()
        #expect(ThemeReader.theme == Settings(theme: "dark"))
        #expect(bridge.capability(Settings.self) == Settings(theme: "dark"))
    }

    @Test("a struct capability can be provided and looked up")
    func structCapability() {
        let bridge = ModuleBridge()
        bridge.provide(Settings.self, instance: Settings(theme: "light"))
        #expect(bridge.capability(Settings.self).theme == "light")
    }
}
