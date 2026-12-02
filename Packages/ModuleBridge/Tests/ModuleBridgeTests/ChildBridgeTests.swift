import Testing
import FeatureModuleKit
import ModuleBridge

@MainActor protocol FirstSub {}
@MainActor protocol SecondSub {}
struct ChildToken: Sendable, Equatable { var value: Int }

/// A module that logs every callback and, given `subs`, owns a child bridge
/// holding them (registered under `FirstSub`, then `SecondSub`).
@MainActor
final class TreeModule: FeatureModule, SessionModule, AlphaProviding, BetaProviding, FirstSub, SecondSub {
    let name: String
    let log: CallLog
    let subs: [TreeModule]
    var child: ChildModuleBridge?
    var onLoad: (ModuleContext) -> Void = { _ in }
    var onConnect: (ModuleContext) -> Void = { _ in }

    init(_ name: String, log: CallLog = CallLog(), subs: [TreeModule] = []) {
        self.name = name
        self.log = log
        self.subs = subs
    }

    convenience init() { self.init("unused") }

    func moduleDidLoad(context: ModuleContext) {
        log.entries.append("\(name).load")
        onLoad(context)
        guard !subs.isEmpty else { return }
        let child = context.makeChildBridge()
        child.register(FirstSub.self, module: subs[0])
        if subs.count > 1 { child.register(SecondSub.self, module: subs[1]) }
        self.child = child
    }

    func moduleDidConnect(context: ModuleContext) {
        log.entries.append("\(name).connect")
        onConnect(context)
    }

    func sceneDidBecomeActive() { log.entries.append("\(name).active") }
    func sessionWillBegin(_ id: SessionIdentifier) { log.entries.append("\(name).willBegin") }
    func sessionDidBegin(_ id: SessionIdentifier) { log.entries.append("\(name).didBegin") }
    func sessionWillEnd(_ id: SessionIdentifier) { log.entries.append("\(name).willEnd") }
    func sessionDidEnd(_ id: SessionIdentifier) { log.entries.append("\(name).didEnd") }
}

@MainActor
struct ChildBridgeTests {
    /// Root: A (owning A1 and A2) then B. With `grandchild`, A1 owns A1x.
    private func makeTree(_ log: CallLog, grandchild: Bool = false) -> (ModuleBridge, TreeModule) {
        let a1 = TreeModule("A1", log: log, subs: grandchild ? [TreeModule("A1x", log: log)] : [])
        let a = TreeModule("A", log: log, subs: [a1, TreeModule("A2", log: log)])
        let bridge = ModuleBridge()
        bridge.register(AlphaProviding.self, module: a)
        bridge.register(BetaProviding.self, module: TreeModule("B", log: log))
        return (bridge, a)
    }

    @Test("phase order across a two-level tree")
    func twoLevelOrder() {
        let log = CallLog()
        makeTree(log).0.bootstrap()
        #expect(log.entries == [
            "A.load", "B.load", "A1.load", "A2.load",
            "A.connect", "B.connect", "A1.connect", "A2.connect",
        ])
    }

    @Test("phase order across a three-level tree")
    func threeLevelOrder() {
        let log = CallLog()
        makeTree(log, grandchild: true).0.bootstrap()
        #expect(log.entries == [
            "A.load", "B.load", "A1.load", "A2.load", "A1x.load",
            "A.connect", "B.connect", "A1.connect", "A2.connect", "A1x.connect",
        ])
    }

    @Test("a sub-module sees capabilities from its child scope, its parent and the App")
    func capabilitiesFlowDown() {
        let log = CallLog()
        let a1 = TreeModule("A1")
        a1.onLoad = { $0.provide(ChildToken.self, instance: ChildToken(value: 7)) }
        let a2 = TreeModule("A2")
        a2.onConnect = { context in
            log.entries.append("token:\(context.capability(ChildToken.self).value)")
            log.entries.append("theme:\(context.capability(Settings.self).theme)")
            log.entries.append("clock:\(context.capability(TestClock.self).now)")
        }
        let a = TreeModule("A", subs: [a1, a2])
        a.onLoad = { $0.provide(Settings.self, instance: Settings(theme: "parent")) }
        let bridge = ModuleBridge()
        bridge.provide(TestClock.self, instance: FixedClock())
        bridge.register(AlphaProviding.self, module: a)
        bridge.bootstrap()
        #expect(log.entries == ["token:7", "theme:parent", "clock:42"])
    }

    @Test("the owner resolves its sub-modules after bootstrap")
    func ownerResolves() {
        let log = CallLog()
        let (bridge, a) = makeTree(log)
        bridge.bootstrap()
        #expect(a.child?.resolve(FirstSub.self) as? TreeModule === a.subs[0])
        #expect(a.child?.resolve(SecondSub.self) as? TreeModule === a.subs[1])
    }

    @Test("scene events reach the tree owner-first, depth-first")
    func sceneOrder() {
        let log = CallLog()
        let bridge = makeTree(log).0
        bridge.bootstrap()
        log.entries = []
        bridge.sceneDidBecomeActive()
        #expect(log.entries == ["A.active", "A1.active", "A2.active", "B.active"])

        let deepLog = CallLog()
        let deep = makeTree(deepLog, grandchild: true).0
        deep.bootstrap()
        deepLog.entries = []
        deep.sceneDidBecomeActive()
        #expect(deepLog.entries == ["A.active", "A1.active", "A1x.active", "A2.active", "B.active"])
    }

    @Test("session will-events reach the whole tree before any did-event")
    func sessionOrder() {
        let log = CallLog()
        let bridge = makeTree(log).0
        bridge.bootstrap()
        log.entries = []
        bridge.beginSession(TestSession.unlocked)
        bridge.endSession()
        #expect(log.entries == [
            "A.willBegin", "A1.willBegin", "A2.willBegin", "B.willBegin",
            "A.didBegin", "A1.didBegin", "A2.didBegin", "B.didBegin",
            "A.willEnd", "A1.willEnd", "A2.willEnd", "B.willEnd",
            "A.didEnd", "A1.didEnd", "A2.didEnd", "B.didEnd",
        ])
    }
}
