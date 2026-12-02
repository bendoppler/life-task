import Testing
import FeatureModuleKit
import ModuleBridge

@MainActor protocol SessionAProviding {}
@MainActor protocol SessionBProviding {}
extension SpySessionModule: SessionAProviding, SessionBProviding {}

@MainActor
struct SessionTests {
    private func makeBridge(_ log: CallLog) -> ModuleBridge {
        let bridge = ModuleBridge()
        bridge.register(SessionAProviding.self, module: SpySessionModule(name: "A", log: log))
        bridge.register(AlphaProviding.self, module: SpyModule(name: "P", log: log))
        bridge.register(SessionBProviding.self, module: SpySessionModule(name: "B", log: log))
        bridge.bootstrap()
        log.entries = []
        return bridge
    }

    @Test("begin delivers will-begin to every session module before any did-begin")
    func beginOrder() {
        let log = CallLog()
        let bridge = makeBridge(log)
        bridge.beginSession(TestSession.unlocked)
        #expect(log.entries == [
            "A.willBegin:unlocked", "B.willBegin:unlocked",
            "A.didBegin:unlocked", "B.didBegin:unlocked",
        ])
        #expect(bridge.currentSession?.rawValue == "unlocked")
    }

    @Test("end delivers will-end then did-end and clears currentSession")
    func endOrder() {
        let log = CallLog()
        let bridge = makeBridge(log)
        bridge.beginSession(TestSession.unlocked)
        log.entries = []
        bridge.endSession()
        #expect(log.entries == [
            "A.willEnd:unlocked", "B.willEnd:unlocked",
            "A.didEnd:unlocked", "B.didEnd:unlocked",
        ])
        #expect(bridge.currentSession == nil)
    }

    @Test("plain FeatureModules receive no session events")
    func plainModulesSkipped() {
        let log = CallLog()
        let bridge = ModuleBridge()
        bridge.register(AlphaProviding.self, module: SpyModule(name: "P", log: log))
        bridge.bootstrap()
        log.entries = []
        bridge.beginSession(TestSession.unlocked)
        bridge.authenticateSession()
        bridge.deauthenticateSession()
        bridge.endSession()
        #expect(log.entries.isEmpty)
    }

    @Test("authenticate and deauthenticate reach every session module")
    func authenticate() {
        let log = CallLog()
        let bridge = makeBridge(log)
        bridge.beginSession(TestSession.unlocked)
        log.entries = []
        bridge.authenticateSession()
        bridge.deauthenticateSession()
        #expect(log.entries == [
            "A.auth:unlocked", "B.auth:unlocked",
            "A.deauth:unlocked", "B.deauth:unlocked",
        ])
    }

    @Test("two sessions in sequence carry their own identifiers")
    func sequence() {
        let log = CallLog()
        let bridge = makeBridge(log)
        bridge.beginSession(TestSession.unlocked)
        bridge.endSession()
        log.entries = []
        bridge.beginSession(TestSession.onboarding)
        bridge.endSession()
        #expect(log.entries == [
            "A.willBegin:onboarding", "B.willBegin:onboarding",
            "A.didBegin:onboarding", "B.didBegin:onboarding",
            "A.willEnd:onboarding", "B.willEnd:onboarding",
            "A.didEnd:onboarding", "B.didEnd:onboarding",
        ])
    }
}
