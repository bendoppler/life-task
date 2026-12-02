/// What the App passes in: only the generated AppSession conforms.
public protocol SessionName: Sendable { var rawValue: String { get } }

public struct SessionIdentifier: Hashable, Sendable {
    public let rawValue: String
    package init(rawValue: String) { self.rawValue = rawValue }
}

/// A module that cares about sessions (logged in, unlocked). Opt in by conforming.
@MainActor
public protocol SessionModule: FeatureModule {
    func sessionWillBegin(_ id: SessionIdentifier)
    func sessionDidBegin(_ id: SessionIdentifier)
    func sessionWillEnd(_ id: SessionIdentifier)
    func sessionDidEnd(_ id: SessionIdentifier)
    func sessionDidAuthenticate(_ id: SessionIdentifier)
    func sessionDidDeauthenticate(_ id: SessionIdentifier)
}

public extension SessionModule {
    func sessionWillBegin(_ id: SessionIdentifier) {}
    func sessionDidBegin(_ id: SessionIdentifier) {}
    func sessionWillEnd(_ id: SessionIdentifier) {}
    func sessionDidEnd(_ id: SessionIdentifier) {}
    func sessionDidAuthenticate(_ id: SessionIdentifier) {}
    func sessionDidDeauthenticate(_ id: SessionIdentifier) {}
}
