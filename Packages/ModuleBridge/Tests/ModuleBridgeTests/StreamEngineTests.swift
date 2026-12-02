import Testing
import FeatureModuleKit
import ModuleBridge

@MainActor
struct StreamEngineTests {
    @Test("open provides App dependencies before bootstrap so modules see them in phase 2")
    func dependenciesBeforeBootstrap() {
        ThemeReader.theme = nil
        let engine = ModuleStreamEngine<Int, TestSession> { bridge in
            bridge.register(ThemeReading.self, module: ThemeReader())
            bridge.bootstrap()
            return 1
        }
        engine.open { $0.provide(Settings.self, instance: Settings(theme: "light")) }
        #expect(ThemeReader.theme == Settings(theme: "light"))
    }

    @Test("modules is the value the bootstrap closure returned")
    func modulesValue() {
        let engine = ModuleStreamEngine<String, TestSession> { bridge in
            bridge.bootstrap()
            return "built"
        }
        engine.open()
        #expect(engine.modules == "built")
    }

    @Test("several sessions in sequence on one stream")
    func sessionsInSequence() {
        let log = CallLog()
        let engine = ModuleStreamEngine<Void, TestSession> { bridge in
            bridge.register(SessionAProviding.self, module: SpySessionModule(name: "A", log: log))
            bridge.bootstrap()
        }
        engine.open()
        engine.beginSession(.unlocked)
        #expect(engine.currentSession?.rawValue == "unlocked")
        engine.authenticateSession()
        engine.deauthenticateSession()
        engine.endSession()
        #expect(engine.currentSession == nil)
        engine.beginSession(.onboarding)
        engine.endSession()
        #expect(log.entries == [
            "A.willBegin:unlocked", "A.didBegin:unlocked",
            "A.auth:unlocked", "A.deauth:unlocked",
            "A.willEnd:unlocked", "A.didEnd:unlocked",
            "A.willBegin:onboarding", "A.didBegin:onboarding",
            "A.willEnd:onboarding", "A.didEnd:onboarding",
        ])
    }

    @Test("scene calls reach modules")
    func sceneCalls() {
        let log = CallLog()
        let engine = ModuleStreamEngine<Void, TestSession> { bridge in
            bridge.register(AlphaProviding.self, module: SpyModule(name: "P", log: log))
            bridge.bootstrap()
        }
        engine.open()
        log.entries = []
        engine.sceneDidBecomeActive()
        engine.sceneDidBecomeInactive()
        engine.sceneDidEnterBackground()
        #expect(log.entries == ["P.active", "P.inactive", "P.background"])
    }
}
