import Testing
import FeatureModuleKit
import ModuleBridge

@MainActor
struct SceneTests {
    @Test("each scene callback reaches every module in order")
    func sceneCallbacksInOrder() {
        let log = CallLog()
        let bridge = ModuleBridge()
        bridge.register(AlphaProviding.self, module: SpyModule(name: "A", log: log))
        bridge.register(BetaProviding.self, module: SpyModule(name: "B", log: log))
        bridge.bootstrap()
        log.entries = []
        bridge.sceneDidBecomeActive()
        bridge.sceneDidBecomeInactive()
        bridge.sceneDidEnterBackground()
        #expect(log.entries == [
            "A.active", "B.active",
            "A.inactive", "B.inactive",
            "A.background", "B.background",
        ])
    }
}
