@MainActor
public protocol BetaProviding: AnyObject {
    var didLoad: Bool { get }
    var sessionNames: [String] { get }
}
