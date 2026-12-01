import Testing
import FeatureModuleKit
import ModuleBridge

@MainActor
struct BootstrapTests {
    @Test("bootstrap loads every module before connecting any")
    func loadsBeforeConnecting() {
        let log = CallLog()
        let bridge = ModuleBridge()
        bridge.register(AlphaProviding.self, module: SpyModule(name: "A", log: log))
        bridge.register(BetaProviding.self, module: SpyModule(name: "B", log: log))
        bridge.bootstrap()
        #expect(log.entries == ["A.load", "B.load", "A.connect", "B.connect"])
    }

    @Test("registration order is kept")
    func registrationOrderKept() {
        let log = CallLog()
        let bridge = ModuleBridge()
        bridge.register(AlphaProviding.self, module: SpyModule(name: "C", log: log))
        bridge.register(BetaProviding.self, module: SpyModule(name: "A", log: log))
        bridge.register(SpyModule.self, module: SpyModule(name: "B", log: log))
        bridge.bootstrap()
        #expect(log.entries == ["C.load", "A.load", "B.load", "C.connect", "A.connect", "B.connect"])
    }
}
