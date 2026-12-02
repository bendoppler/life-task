import FeatureModuleKit

@MainActor
final class CallLog {
    var entries: [String] = []
}

@MainActor protocol AlphaProviding {}
@MainActor protocol BetaProviding {}

@MainActor
final class SpyModule: FeatureModule, AlphaProviding, BetaProviding {
    let name: String
    let log: CallLog

    init(name: String, log: CallLog) {
        self.name = name
        self.log = log
    }

    convenience init() {
        self.init(name: "unused", log: CallLog())
    }

    func moduleDidLoad(context: ModuleContext) { log.entries.append("\(name).load") }
    func moduleDidConnect(context: ModuleContext) { log.entries.append("\(name).connect") }
    func sceneDidBecomeActive() { log.entries.append("\(name).active") }
    func sceneDidBecomeInactive() { log.entries.append("\(name).inactive") }
    func sceneDidEnterBackground() { log.entries.append("\(name).background") }
}

enum TestSession: String, SessionName { case unlocked, onboarding }

@MainActor
final class SpySessionModule: SessionModule {
    let name: String
    let log: CallLog

    init(name: String, log: CallLog) {
        self.name = name
        self.log = log
    }

    convenience init() {
        self.init(name: "unused", log: CallLog())
    }

    func sessionWillBegin(_ id: SessionIdentifier) { log.entries.append("\(name).willBegin:\(id.rawValue)") }
    func sessionDidBegin(_ id: SessionIdentifier) { log.entries.append("\(name).didBegin:\(id.rawValue)") }
    func sessionWillEnd(_ id: SessionIdentifier) { log.entries.append("\(name).willEnd:\(id.rawValue)") }
    func sessionDidEnd(_ id: SessionIdentifier) { log.entries.append("\(name).didEnd:\(id.rawValue)") }
    func sessionDidAuthenticate(_ id: SessionIdentifier) { log.entries.append("\(name).auth:\(id.rawValue)") }
    func sessionDidDeauthenticate(_ id: SessionIdentifier) { log.entries.append("\(name).deauth:\(id.rawValue)") }
}
